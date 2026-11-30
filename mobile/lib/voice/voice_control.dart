import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';

import '../app_settings.dart';
import '../services/command_api.dart';
import 'question_recorder.dart';
import 'speaker.dart';

/// Voice control (step 6.14): the user talks to the app, no button needed.
///
/// It listens in short pieces, only while the app is silent. When a voice
/// starts in a piece:
///   - if the app had started talking, it is the app's own voice: thrown away;
///   - otherwise it is the user: the app goes QUIET (no descriptions) until the
///     sentence is finished and handled, so it never talks over the user.
/// Only pieces with the user's voice are sent to the server. Nothing is stored.
///
/// Used by the start screen ("say start"), the live screen and Settings.
class VoiceControl {
  VoiceControl({
    required this.screen,
    required this.sessionId,
    required this.onResult,
    this.photo,
    this.onUserSpeaking,
    this.onUserDone,
    this.askServer = true,
  });

  final String screen; // "start" | "live" | "settings"
  final String Function() sessionId;
  final Future<void> Function(CommandResult result) onResult;
  final Future<Uint8List?> Function()? photo; // the photo at that moment (live screen)

  /// The user started talking: the screen stops its automatic descriptions.
  final VoidCallback? onUserSpeaking;

  /// The user's sentence was handled (or was nothing): descriptions may continue.
  final VoidCallback? onUserDone;

  /// false = do not send to the server: any sentence from the user is enough
  /// (the start screen: "say start" must open the camera at once).
  final bool askServer;

  Future<Uint8List?>? _photoNow; // taken WHILE the user speaks, so it is ready at the end
  DateTime _deafUntil = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _lastWaitLog = DateTime.fromMillisecondsSinceEpoch(0);

  /// Step 6.23: why voice control is not listening right now (printed every 5 s at most).
  void _logWait() {
    final now = DateTime.now();
    if (now.difference(_lastWaitLog) < const Duration(seconds: 5)) return;
    _lastWaitLog = now;
    final why = [
      if (_paused) 'paused',
      if (_busy) 'waiting for the server',
      if (Speaker.instance.isSpeaking) 'the app is speaking',
      if (now.isBefore(_deafUntil)) 'a setting is being read aloud',
    ].join(', ');
    debugPrint('Vision Assistant: voice control ($screen) not listening: $why');
  }

  /// Step 6.22: do not take what is heard in the next [time] as the user's voice. After a
  /// switch is changed, the phone's screen reader (TalkBack) reads it aloud, and voice
  /// control heard it ("Voice control, on, talk to the app ...") and took it for "repeat".
  void deafFor(Duration time) {
    _deafUntil = DateTime.now().add(time);
  }

  final QuestionRecorder _recorder = QuestionRecorder();
  bool _running = false;
  bool _paused = false;
  bool _busy = false; // a piece is on its way to the server
  bool _disposed = false;

  /// Starts listening if "Voice control" is on in Settings.
  void start() {
    if (_disposed || _running || !AppSettings.voiceControl) return;
    _running = true;
    _paused = false;
    unawaited(_loop().catchError((Object e) {
      // Step 6.23: never die silently: say it, and start again.
      debugPrint('Vision Assistant: voice control ($screen) stopped by an error: $e');
      _running = false;
      if (!_disposed && !_paused) Future<void>.delayed(const Duration(seconds: 2), start);
    }));
    debugPrint('Vision Assistant: voice control on ($screen)');
  }

  /// Stop listening for a while (a question by button, Settings open, app in the background).
  Future<void> pause() async {
    _paused = true;
    Speaker.instance.quiet = false;
    if (_recorder.isRecording) await _recorder.stop();
  }

  void resume() {
    _paused = false;
    if (!_running) start();
  }

  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _running = false;
    Speaker.instance.quiet = false;
    try {
      await _recorder.dispose();
    } catch (_) {}
  }

  Future<void> _loop() async {
    while (_running) {
      if (_paused || _busy || Speaker.instance.isSpeaking || DateTime.now().isBefore(_deafUntil)) {
        _logWait();
        await Future<void>.delayed(const Duration(milliseconds: 300));
        continue;
      }

      final spokenBefore = Speaker.instance.spokenCount;
      final pieceDone = Completer<void>();
      var userSpeaking = false;
      var ownVoice = false;
      bool ok;
      try {
        ok = await _recorder.start(
          autoStop: true, // 1 s of silence after speaking, or 6 s with nobody speaking
          silence: const Duration(milliseconds: 1000),
          ignoreNoise: true, // background noise is never taken for a voice
          onAutoStop: () {
            if (!pieceDone.isCompleted) pieceDone.complete();
          },
          onVoiceStart: () {
            if (Speaker.instance.isSpeaking || Speaker.instance.spokenCount != spokenBefore) {
              ownVoice = true; // the microphone hears the app itself
              if (!pieceDone.isCompleted) pieceDone.complete();
              return;
            }
            userSpeaking = true;
            Speaker.instance.quiet = true; // do not talk over the user
            onUserSpeaking?.call();
            if (askServer) _photoNow = photo?.call(); // the camera works while the user talks
          },
        );
      } catch (e) {
        if (_disposed) return;
        debugPrint('Vision Assistant: voice control microphone problem $e');
        await Future<void>.delayed(const Duration(seconds: 2));
        continue;
      }
      if (_disposed) return;
      if (!ok) {
        debugPrint('Vision Assistant: voice control off (no microphone permission)');
        _running = false;
        return;
      }

      // Wait for the end of the piece. Before the user speaks, stop early if the
      // app starts talking (the piece would contain the app's voice).
      while (!pieceDone.isCompleted &&
          _running &&
          !_paused &&
          (userSpeaking || Speaker.instance.spokenCount == spokenBefore)) {
        await Future.any([pieceDone.future, Future<void>.delayed(const Duration(milliseconds: 200))]);
      }
      // A real sentence: at least about half a second of voice (a door slam or a cough is shorter).
      final heardVoice = _recorder.heardVoice && _recorder.voiceMs >= 400; // a word, not a door slam
      final audio = await _recorder.stop();

      final deaf = DateTime.now().isBefore(_deafUntil); // something was read aloud meanwhile
      if (userSpeaking || ownVoice) {
        debugPrint('Vision Assistant: voice control ($screen) piece: user=$userSpeaking own voice=$ownVoice '
            'voice ${_recorder.voiceMs} ms, sound ${audio?.length ?? 0} bytes'
            '${deaf ? ', ignored (setting read aloud)' : ''}');
      }
      if (!userSpeaking || ownVoice || deaf || !_running || _paused || audio == null || !heardVoice) {
        if (userSpeaking) _userDone();
        _photoNow = null;
        continue; // nobody spoke to the app, or it was the app's own voice
      }

      if (!askServer) {
        // Start screen: the user said something = "start". No server, no waiting.
        _userDone();
        if (_running && !_paused) {
          await onResult(CommandResult(
            heard: '',
            language: AppSettings.language.name,
            languageChanged: false,
            intent: 'start_camera',
            value: null,
            text: '',
          ));
        }
        continue;
      }

      _busy = true;
      try {
        final picture = await (_photoNow ?? Future<Uint8List?>.value(null));
        _photoNow = null;
        final result = await CommandApi.send(
          audio: audio,
          language: AppSettings.language.name,
          screen: screen,
          sessionId: sessionId(),
          photo: picture,
        );
        debugPrint('Vision Assistant: voice "${result.heard}" -> ${result.intent} ${result.value ?? ''} '
            '(${result.language}${result.languageChanged ? ', switch' : ''})');
        _userDone(); // before the answer, so the answer is not blocked
        if (_running && !_paused && !result.ignore) await onResult(result);
      } catch (e) {
        debugPrint('Vision Assistant: voice command problem $e');
        _userDone();
        await Future<void>.delayed(const Duration(seconds: 2)); // server off: do not loop fast
      } finally {
        _busy = false;
      }
    }
  }

  void _userDone() {
    Speaker.instance.quiet = false;
    onUserDone?.call();
  }
}
