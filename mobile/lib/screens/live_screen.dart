import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sensors_plus/sensors_plus.dart';

import '../app_settings.dart';
import '../config.dart';
import '../services/ask_api.dart';
import '../services/auth_service.dart';
import '../services/command_api.dart';
import '../services/describe_api.dart';
import '../services/live_share.dart';
import '../services/phone_camera.dart';
import '../services/photo_tools.dart';
import '../services/session_store.dart';
import '../services/settings_store.dart';
import '../theme/app_colors.dart';
import '../theme/app_icons.dart';
import '../theme/app_sizes.dart';
import '../theme/app_text.dart';
import '../voice/haptics.dart';
import '../voice/morse.dart';
import '../voice/morse_teller.dart';
import '../voice/question_recorder.dart';
import '../voice/speaker.dart';
import '../voice/voice_control.dart';
import '../voice/voice_prompts.dart';
import '../widgets/alert_banner.dart';
import '../widgets/answer_sheet.dart';
import '../widgets/morse_display.dart';
import '../widgets/object_overlay.dart';
import 'settings_screen.dart';

/// Design screen 5: the live camera (main page).
///
/// Every 2 seconds, and when the user taps the screen, it takes a photo,
/// sends it to the AI server, then speaks and shows the answer.
/// Rules from docs/api-contract.md:
///   1. alert        -> vibrate, red banner, speak the alert (interrupts anything)
///   2. new scene/tap -> speak and show the text
///   3. objects      -> drawn on the camera image
///   Never a new photo while waiting for the last answer.
///
/// Vibration mode (step 6.3): every message goes through [_tell], which speaks it,
/// vibrates it in Morse, or both (Settings -> Receive information by).
class LiveScreen extends StatefulWidget {
  const LiveScreen({super.key});

  @override
  State<LiveScreen> createState() => _LiveScreenState();
}

class _LiveScreenState extends State<LiveScreen> with WidgetsBindingObserver {
  PhoneCamera? _camera; // live video (WebRTC) or photos only (step 6.20b)
  String? _cameraError;

  // ---------- What the screen shows ----------
  String _text = 'Starting the camera...';
  String _status = 'Starting';
  List<DetectedObject> _objects = const [];
  AlertLevel? _alertLevel;
  String? _alertText;

  // ---------- The photo loop ----------
  Timer? _everyTwoSeconds;
  bool _waitingForServer = false; // true = a photo is on its way, do not send another
  bool _tapWaiting = false; // the user tapped while we were waiting: describe right after
  bool _serverDown = false; // true after a failed request, so we speak the problem only once
  bool _sceneNotSpokenYet = false; // a new scene arrived while the app was speaking: say it next time

  // ---------- Asking by voice (step 6.6) ----------
  final QuestionRecorder _recorder = QuestionRecorder();
  bool _starting = false; // between the press and the microphone being on
  Future<void>? _closing; // step 6.26: the camera that is still closing (app in the background)
  bool _opening = false; // step 6.26: the camera is being opened: never twice at once
  bool _listening = false; // recording the question
  bool _thinking = false; // the question is on its way to the server
  Future<Uint8List?>? _questionPhoto; // the photo taken when the question started
  Uint8List? _resultPhoto; // the photo of the description being shown (kept for replay if allowed, step 6.13)

  // ---------- Voice control (step 6.14): talk to the app, no button ----------
  VoiceControl? _voice;
  bool _pausedByVoice = false; // the user said "stop": no automatic descriptions until "start"

  // ---------- Repeat (step 6.7): shake the phone, or tap the answer ----------
  String? _lastSaid; // the last description / alert / answer given
  String? _lastMorse;
  StreamSubscription<UserAccelerometerEvent>? _shakeSub;
  DateTime _shakeStart = DateTime(2000);
  DateTime _lastShake = DateTime(2000);
  int _shakeHits = 0;

  // ---------- Volume button to ask (step 6.7) ----------
  DateTime? _volumeDownAt;

  /// One id per opening of the camera, e.g. "2026-10-28_12-40-05".
  /// The same id names the session in Firebase (step 5.5).
  String _sessionId = '';

  String get _language => AppSettings.language.name; // "en", "ar" or "fr"
  String _prompt(String id) => VoicePrompts.get(id, AppSettings.language);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    HardwareKeyboard.instance.addHandler(_onKey); // volume buttons (step 6.7)
    _listenForShake(); // shake = repeat (step 6.7)
    _startCamera();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    HardwareKeyboard.instance.removeHandler(_onKey);
    _shakeSub?.cancel();
    _stopLoop();
    SessionStore.end(); // the camera closes: the session ends in Firebase
    unawaited(_voice?.dispose());
    Speaker.instance.listenGap = Duration.zero;
    unawaited(_recorder.dispose());
    unawaited(_camera?.dispose());
    Speaker.instance.stop();
    MorseTeller.instance.stop();
    super.dispose();
  }

  // =====================================================================
  // Camera on / off
  // =====================================================================

  /// Turn the camera off when the app goes to the background
  /// (privacy, and other apps can use it), and on again when it comes back.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final camera = _camera;
    debugPrint('Vision Assistant: app ${state.name}');
    if (state == AppLifecycleState.inactive || state == AppLifecycleState.paused) {
      _stopLoop();
      unawaited(_voice?.pause()); // never listen in the background
      SessionStore.end(); // app in the background: this session is over
      if (camera != null) {
        _camera = null;
        _closing = camera.dispose(); // step 6.26: the next opening waits for it
        if (mounted) setState(() {});
      }
    } else if (state == AppLifecycleState.resumed && _camera == null) {
      unawaited(_comeBack());
    }
  }

  /// Step 6.26: back from the background. First let the old camera finish closing (live
  /// video holds it a little longer), then open it again. Voice control listens again
  /// even if the camera cannot open, so the user can still talk to the app.
  Future<void> _comeBack() async {
    final closing = _closing;
    _closing = null;
    if (closing != null) {
      try {
        await closing.timeout(const Duration(seconds: 3));
      } catch (_) {}
    }
    if (!mounted || _camera != null) return;
    await _startCamera();
    if (mounted && _camera == null) _startVoice();
  }

  Future<void> _startCamera() async {
    if (_opening) return; // already opening (two "resumed" in a row)
    _opening = true;
    try {
      // Step 6.20b: live video to the server (WebRTC), or photos only (Settings -> Live video).
      final controller = await PhoneCamera.open(liveVideo: AppSettings.liveVideo);
      if (!mounted) {
        await controller.dispose();
        return;
      }

      final liveStart = _prompt(PromptId.liveStart);
      setState(() {
        _camera = controller;
        _cameraError = null;
        _text = liveStart;
        _status = _autoStatus;
      });

      await Speaker.instance.configure(language: AppSettings.language, speed: AppSettings.speechSpeed);
      unawaited(_tell(liveStart, morse: 'OK'));

      // A new session starts every time the camera opens (and after the background).
      _sessionId = _newSessionId();
      SessionStore.start(_sessionId);
      controller.startStreaming(_sessionId); // live video: the server sees what the camera sees
      // Live watching (step 6.5d): say who starts watching from the web.
      LiveShare.instance.start(_sessionId, onFamilyJoined: _familyJoined);
      _pausedByVoice = false; // a new session always starts describing
      _startLoop();
      _startVoice();
    } on CameraUnavailable catch (e) {
      if (mounted) setState(() => _cameraError = e.message);
    } on CameraException catch (e) {
      if (mounted) setState(() => _cameraError = 'The camera could not start (${e.code}).');
    } catch (e) {
      debugPrint('Vision Assistant: the camera could not start ($e)');
      if (mounted) setState(() => _cameraError = 'The camera could not start.');
    } finally {
      _opening = false;
    }
  }

  /// Settings -> "Live video" changed: open the camera the other way, same session.
  Future<void> _switchCameraKind() async {
    final old = _camera;
    if (old == null || old.isLive == AppSettings.liveVideo) return;
    setState(() => _camera = null);
    await old.dispose();
    try {
      final camera = await PhoneCamera.open(liveVideo: AppSettings.liveVideo);
      if (!mounted) {
        await camera.dispose();
        return;
      }
      setState(() {
        _camera = camera;
        _cameraError = null;
      });
      camera.startStreaming(_sessionId);
    } on CameraUnavailable catch (e) {
      if (mounted) setState(() => _cameraError = e.message);
    } on CameraException catch (e) {
      if (mounted) setState(() => _cameraError = 'The camera could not start (${e.code}).');
    }
  }

  // =====================================================================
  // The photo loop: every 2 seconds, and on tap
  // =====================================================================

  /// Automatic photos at the speed chosen in Options / Settings.
  /// "Off" = no automatic photos: the user taps to describe.
  void _startLoop() {
    _everyTwoSeconds?.cancel();
    _everyTwoSeconds = null;
    if (_pausedByVoice) return; // the user said "stop" (step 6.14)
    final seconds = AppSettings.describeEverySec;
    if (seconds <= 0) return;
    _everyTwoSeconds = Timer.periodic(Duration(seconds: seconds), (_) => _describe(trigger: 'auto'));
  }

  String get _autoStatus => AppSettings.describeEverySec <= 0
      ? 'Tap the screen to describe'
      : 'Auto · every ${AppSettings.describeEverySec} seconds';

  void _stopLoop() {
    _everyTwoSeconds?.cancel();
    _everyTwoSeconds = null;
  }

  /// The user tapped the camera image: "describe now".
  void _onTap() {
    if (_listening) {
      _finishQuestion(); // tapping while asking = "I finished my question"
      return;
    }
    Haptics.tap(); // 1 short vibration = "I got your tap"
    if (_waitingForServer) {
      _tapWaiting = true; // a photo is already on its way: describe right after it
    } else {
      _describe(trigger: 'tap');
    }
  }

  Future<void> _describe({required String trigger}) async {
    final camera = _camera;
    if (camera == null || !camera.ready) return;
    if (_waitingForServer || camera.busy) return; // never two at once
    _waitingForServer = true;

    // If a tap takes more than 2 seconds, say "One moment" so the user knows.
    Timer? oneMoment;
    if (trigger == 'tap') {
      oneMoment = Timer(AppConfig.sayWaitingAfter, () {
        _tell(_prompt(PromptId.waiting)); // spoken only: a tap already gave a short buzz
      });
    }

    try {
      // 1. Take the photo (a frame of the live video, or a camera photo whose file is
      //    deleted at once: privacy + phone storage).
      final cameraJpeg = await camera.takeJpeg();
      if (cameraJpeg == null) {
        oneMoment?.cancel();
        return;
      }

      // 2. Upright, JPEG, longest side 640 px (as in the API contract).
      final photo = await preparePhoto(cameraJpeg);

      // Someone watching on the web? Send them the picture now, without
      // waiting for the AI (step 6.5e).
      LiveShare.instance.sendPhoto(photo);
      _resultPhoto = photo;

      // 3. Ask the server.
      final result = await DescribeApi.describe(
        photo: photo,
        language: _language,
        sessionId: _sessionId,
        trigger: trigger,
      );
      oneMoment?.cancel();
      if (!mounted) return;
      _showResult(result, trigger: trigger);
      // "Record session video" on: one frame of the video for every photo (step 6.13b).
      SessionStore.addFrame(photo, result);
      // ...then the sentence, the alert and the boxes for that picture.
      unawaited(LiveShare.instance.sendResult(result));
    } on ServerProblem catch (problem) {
      oneMoment?.cancel();
      debugPrint('Vision Assistant: $problem');
      if (mounted) _showProblem(problem);
    } on CameraException catch (e) {
      oneMoment?.cancel();
      debugPrint('Vision Assistant: camera problem ${e.code}');
    } catch (e) {
      oneMoment?.cancel();
      debugPrint('Vision Assistant: unexpected problem $e');
    } finally {
      _waitingForServer = false;
      if (_tapWaiting && mounted) {
        _tapWaiting = false;
        unawaited(_describe(trigger: 'tap'));
      }
    }
  }

  // =====================================================================
  // Showing and speaking the answer
  // =====================================================================

  void _showResult(DescribeResult result, {required String trigger}) {
    // A description that arrives while the user is asking: keep quiet, the
    // microphone is on (and the user is waiting for their answer).
    if (_starting || _listening || _thinking) return;
    // "Obstacle alerts" off in Settings: an alert becomes a normal description.
    if (!AppSettings.obstacleAlerts && result.alertLevel != null) {
      result = result.withoutAlert();
    }
    final badPhoto = result.photoProblem != null; // advice ("hold the phone still"), not a description

    // The server answered again after a problem: say so once.
    if (_serverDown) {
      _serverDown = false;
      unawaited(_tell(_prompt(PromptId.online), morse: 'OK'));
    }

    final hadAlert = _alertLevel != null;
    final newAlert = result.alertLevel != null && result.alertText != _alertText;
    final speakScene = result.sceneChanged || _sceneNotSpokenYet || trigger == 'tap' || hadAlert;

    // Count each NEW description once in Firebase (not the repeats), and add
    // it to the session's history (step 6.8). Photo advice is not counted.
    if (!badPhoto && result.alertLevel == null && (result.sceneChanged || trigger == 'tap' || hadAlert)) {
      SessionStore.countDescription(
        result.text,
        objects: result.rawObjects,
        serverMs: result.serverMs,
        photo: _resultPhoto,
        faces: result.faces, // blurred before saving (step 6.15)
      );
    }

    setState(() {
      _objects = result.objects; // rule 3: always draw the objects
      _alertLevel = result.alertLevel;
      _alertText = result.alertText;
      if (result.alertText != null) {
        _text = result.alertText!;
        _status = 'Alert · $_givenBy';
      } else if (speakScene) {
        _text = result.text;
        _status = 'Just now · $_givenBy';
      }
    });

    // Nothing found: nothing new is vibrated, so the Morse card must not keep
    // showing the old message (it would not match "Nothing detected").
    if (result.objects.isEmpty && result.alertLevel == null) MorseTeller.instance.clearIfIdle();

    // Rule 1: an alert interrupts everything. Only once per alert, not every 2 seconds.
    if (result.alertLevel != null) {
      if (newAlert || trigger == 'tap') {
        SessionStore.countAlert(
          result.alertText!,
          level: result.alertLevel!.name, // "stop" or "careful"
          objects: result.rawObjects,
          serverMs: result.serverMs,
          photo: _resultPhoto,
          faces: result.faces,
        );
        final isStop = result.alertLevel == AlertLevel.stop;
        // In vibration mode the Morse message starts with the same long buzz,
        // so the normal alert buzz is not played twice.
        if (!AppSettings.vibrationMode) isStop ? Haptics.stop() : Haptics.careful();
        unawaited(_tell(
          result.alertText!,
          morse: _morseFor(result.objects, dangerFirst: true) ?? (isStop ? 'STOP' : 'CAREFUL'),
          priority: SpeechPriority.alert,
          alert: isStop ? MorseAlert.stop : MorseAlert.careful,
          remember: true,
        ));
      }
      return;
    }

    // The danger is gone: "Path clear." followed by the new scene.
    if (hadAlert) {
      final message = '${_prompt(PromptId.alertClear)} ${result.text}';
      unawaited(_tell(message, morse: 'CLEAR', remember: true));
      return;
    }

    // Rule 2: answer a tap (interrupts a description) ...
    if (trigger == 'tap') {
      final morse = badPhoto ? 'BLUR' : (_morseFor(result.objects) ?? 'NONE');
      unawaited(_tell(result.text, morse: morse, remember: true));
      return;
    }
    // ... or speak a new scene. A description never interrupts: if the app is
    // busy speaking, it is skipped now and said with the next photo.
    if (speakScene) {
      final morse = badPhoto ? 'BLUR' : _morseFor(result.objects);
      _tell(result.text, morse: morse, priority: SpeechPriority.description, remember: true)
          .then((given) => _sceneNotSpokenYet = !given);
    }
  }

  void _showProblem(ServerProblem problem) {
    switch (problem.kind) {
      case ServerProblemKind.badPhoto:
        unawaited(_tell(_prompt(PromptId.blurry), morse: 'BLUR'));
      case ServerProblemKind.busy:
        unawaited(_tell(_prompt(PromptId.waiting)));
      case ServerProblemKind.notReachable:
        // Speak it once, not every 2 seconds. The loop keeps trying by itself.
        if (!_serverDown) {
          _serverDown = true;
          if (!AppSettings.vibrationMode) Haptics.error(); // in vibration mode: "ERR" in Morse
          final message = _prompt(PromptId.serverError);
          setState(() {
            _text = message;
            _status = 'Not connected · trying again';
            _objects = const [];
          });
          unawaited(_tell(message, morse: 'ERR'));
        }
    }
  }

  // =====================================================================
  // Giving a message: voice, Morse vibration, or both (step 6.3)
  // =====================================================================

  /// Gives one message the way the user chose in Settings ("Receive information by"):
  ///   Voice     -> [spoken] is spoken
  ///   Vibration -> [morse] is vibrated in Morse (nothing if [morse] is null)
  ///   Both      -> both at the same time
  /// The same priority rules apply to both (alert > answer > description).
  /// Returns true if the message was given, false if it was skipped.
  /// [remember]: keep it for "repeat" (descriptions, alerts, answers; not "One moment").
  Future<bool> _tell(
    String spoken, {
    String? morse,
    SpeechPriority priority = SpeechPriority.answer,
    MorseAlert? alert,
    bool remember = false,
  }) async {
    final jobs = <Future<bool>>[
      if (AppSettings.speaks) Speaker.instance.say(spoken, priority: priority),
      if (AppSettings.vibrationMode && morse != null)
        MorseTeller.instance.tell(morse, priority: priority, alert: alert),
    ];
    if (jobs.isEmpty) return false;
    final results = await Future.wait(jobs);
    final given = results.contains(true);
    if (given && remember) {
      _lastSaid = spoken;
      _lastMorse = morse;
    }
    return given;
  }

  // =====================================================================
  // Repeat: shake the phone, or tap the answer (step 6.7)
  // =====================================================================

  /// Says the last description, alert or answer again.
  void _repeatLast() {
    if (_starting || _listening || _thinking) return;
    final said = _lastSaid;
    if (said == null) return;
    Haptics.tap();
    debugPrint('Vision Assistant: repeat "$said"');
    unawaited(_tell(said, morse: _lastMorse));
  }

  /// A shake = 3 strong movements within 0.8 s (gravity removed by the sensor).
  /// Then nothing for 2 s, so one shake repeats only once.
  void _listenForShake() {
    _shakeSub = userAccelerometerEventStream(samplingPeriod: SensorInterval.gameInterval).listen(
      (e) {
        final strength = math.sqrt(e.x * e.x + e.y * e.y + e.z * e.z); // m/s²
        if (strength < 14) return;
        final now = DateTime.now();
        if (now.difference(_shakeStart) > const Duration(milliseconds: 800)) {
          _shakeStart = now;
          _shakeHits = 0;
        }
        _shakeHits++;
        if (_shakeHits >= 3 && now.difference(_lastShake) > const Duration(seconds: 2)) {
          _lastShake = now;
          _shakeHits = 0;
          _repeatLast();
        }
      },
      onError: (Object e) => debugPrint('Vision Assistant: no motion sensor ($e)'),
    );
  }

  // =====================================================================
  // Volume button to ask (step 6.7): Settings -> To ask a question -> Press a volume button
  // =====================================================================

  /// Press = start listening (stops by itself after a pause); press again = done.
  /// Hold = push to talk: releasing sends the question.
  /// In this mode the volume buttons ask, so they do not change the volume.
  bool _onKey(KeyEvent event) {
    if (AppSettings.askMode != AskMode.volumeButton || _camera == null) return false;
    final key = event.logicalKey;
    if (key != LogicalKeyboardKey.audioVolumeUp && key != LogicalKeyboardKey.audioVolumeDown) return false;
    if (event is KeyDownEvent) {
      _volumeDownAt = DateTime.now();
      _askPressed();
    } else if (event is KeyUpEvent) {
      final down = _volumeDownAt;
      _volumeDownAt = null;
      final held = down != null && DateTime.now().difference(down) > const Duration(milliseconds: 800);
      if (held && _listening) _finishQuestion();
    }
    return true; // handled: Android does not change the volume
  }

  // =====================================================================
  // Asking a question by voice (step 6.6)
  // =====================================================================

  /// "Ask a question" tapped, or the screen double-tapped:
  /// first press = start listening (stops by itself after a pause),
  /// second press = "I finished my question".
  void _askPressed() {
    if (_thinking) return;
    if (_listening) {
      _finishQuestion();
    } else {
      _startQuestion(autoStop: true);
    }
  }

  Future<void> _startQuestion({required bool autoStop}) async {
    if (_starting || _listening || _thinking || _camera == null) return;
    _starting = true; // a second press now must not start a second recording
    await _voice?.pause(); // one microphone at a time (step 6.14)
    _stopLoop(); // no descriptions while the user speaks
    await Speaker.instance.stop(); // the microphone must not hear the app
    await MorseTeller.instance.stop();
    Haptics.tap(); // 1 buzz = "speak now"

    bool started;
    try {
      started = await _recorder.start(autoStop: autoStop, onAutoStop: _finishQuestion);
    } catch (e) {
      debugPrint('Vision Assistant: microphone problem $e');
      started = false;
    }
    _starting = false;
    if (!started) {
      unawaited(_tell(_prompt(PromptId.microphoneOff)));
      _startLoop();
      _voice?.resume();
      return;
    }
    _questionPhoto = _photoForQuestion(); // what is in front of the user now
    if (!mounted) return;
    setState(() {
      _listening = true;
      _text = 'Listening… ask your question.';
      _status = AppSettings.askMode == AskMode.holdButton && !autoStop
          ? 'Listening · release when done'
          : 'Listening · tap again when done';
      _objects = const [];
    });
  }

  /// Takes the photo for the question (waits if a description photo is being taken).
  Future<Uint8List?> _photoForQuestion() async {
    for (var i = 0; i < 20 && (_waitingForServer || (_camera?.busy ?? false)); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 150));
    }
    final camera = _camera;
    if (camera == null || !camera.ready) return null;
    try {
      final bytes = await camera.takeJpeg();
      if (bytes == null) return null;
      return await preparePhoto(bytes);
    } catch (e) {
      debugPrint('Vision Assistant: no photo for the question ($e)');
      return null;
    }
  }

  Future<void> _finishQuestion() async {
    if (!_listening) return;
    _listening = false;
    _thinking = true;
    Haptics.tap(); // 1 buzz = "got it"
    final audio = await _recorder.stop();
    final photo = await _questionPhoto;
    _questionPhoto = null;
    await _sendQuestion(audio, photo);
  }

  /// Debug builds only (the emulator's microphone often records silence on
  /// Windows): asks the question recorded in assets/test/question.m4a, with
  /// a real photo. The rest is exactly the same path as a spoken question.
  Future<void> _askTestQuestion() async {
    if (_starting || _listening || _thinking || _camera == null) return;
    _thinking = true;
    _stopLoop();
    await Speaker.instance.stop();
    await MorseTeller.instance.stop();
    Haptics.tap();
    Uint8List? audio;
    try {
      audio = (await rootBundle.load('assets/test/question.m4a')).buffer.asUint8List();
    } catch (e) {
      debugPrint('Vision Assistant: no assets/test/question.m4a ($e)');
    }
    final photo = await _photoForQuestion();
    await _sendQuestion(audio, photo);
  }

  /// Sends the recording + photo to /ask, then shows, speaks and counts the answer.
  Future<void> _sendQuestion(Uint8List? audio, Uint8List? photo) async {
    if (!mounted) {
      _thinking = false;
      return;
    }
    setState(() {
      _text = 'Thinking…';
      _status = 'Your question is on its way';
    });

    try {
      if (audio == null || photo == null) {
        throw const ServerProblem(ServerProblemKind.badPhoto, 'No recording or no photo');
      }
      final answer = await AskApi.ask(photo: photo, audio: audio, language: _language, sessionId: _sessionId);
      if (!mounted) return;
      debugPrint('Vision Assistant: asked "${answer.question}" -> "${answer.text}" (${answer.reason ?? 'ok'})');
      _serverDown = false;
      setState(() {
        _text = answer.text;
        _status = answer.question.isEmpty ? 'Answer · $_givenBy' : 'You asked: "${answer.question}"';
      });
      if (answer.understood) {
        SessionStore.countQuestion(answer.question, answer.text, serverMs: answer.serverMs, photo: photo);
      }
      // Not understood: in Morse just "AGAIN" (ask again), not the whole sentence.
      unawaited(_tell(answer.text, morse: answer.understood ? _morseForAnswer(answer.text) : 'AGAIN', remember: true));
    } on ServerProblem catch (problem) {
      debugPrint('Vision Assistant: $problem');
      // A question that fails is ALWAYS shown and said (never stays on "Thinking…").
      if (mounted) {
        final message = problem.kind == ServerProblemKind.notReachable
            ? _prompt(PromptId.serverError)
            : _prompt(PromptId.blurry);
        setState(() {
          _text = message;
          _status = 'Question not answered · try again';
        });
        unawaited(_tell(message, morse: 'AGAIN'));
      }
    } catch (e) {
      // Anything else (should not happen): never leave the screen on "Thinking…".
      debugPrint('Vision Assistant: question problem $e');
      if (mounted) {
        setState(() {
          _text = _prompt(PromptId.serverError);
          _status = 'Question not answered · try again';
        });
      }
    } finally {
      _thinking = false;
      if (mounted) {
        _startLoop();
        _voice?.resume(); // listening for voice commands again (step 6.14)
      }
    }
  }

  // =====================================================================
  // Voice control (step 6.14): "repeat", "speak Arabic", "where is the door?"...
  // =====================================================================

  void _startVoice() {
    if (!AppSettings.voiceControl) return;
    // Step 6.22: a short silence after each description, so the user can talk to the app.
    Speaker.instance.listenGap = const Duration(milliseconds: 3500);
    _voice ??= VoiceControl(
      screen: 'live',
      sessionId: () => _sessionId,
      photo: _photoForQuestion, // so a question is answered about what is in front now
      onResult: _onVoice,
      // The user started talking: the photos and detection go on (safety), only
      // the descriptions wait to be spoken (Speaker.quiet), so the app does not talk over the user.
      onUserSpeaking: () {
        if (mounted) setState(() => _status = 'Listening to you…');
      },
      onUserDone: () {
        if (!mounted || _starting || _listening || _thinking) return;
        setState(() => _status = _pausedByVoice ? 'Paused · say "start" to continue' : _autoStatus);
      },
    );
    _voice!.resume();
  }

  Future<void> _onVoice(CommandResult r) async {
    if (!mounted || _starting || _listening || _thinking) return;

    // The user speaks another language, or asked for one: switch first.
    final newLanguage = r.intent == 'set_language' ? r.value : (r.languageChanged ? r.language : null);
    if (newLanguage != null && newLanguage != AppSettings.language.name) {
      await _switchLanguage(newLanguage);
    }

    switch (r.intent) {
      case 'question':
        if (r.text.isEmpty) return;
        setState(() {
          _text = r.text;
          _status = 'You asked: "${r.heard}"';
        });
        SessionStore.countQuestion(r.heard, r.text);
        unawaited(_tell(r.text, morse: _morseForAnswer(r.text), remember: true));
      case 'repeat':
        _repeatLast();
      case 'open_settings':
        unawaited(_openSettings());
      case 'stop_camera':
        _pausedByVoice = true;
        _stopLoop();
        await Speaker.instance.stop();
        setState(() => _status = 'Paused · say "start" to continue');
        unawaited(_tell(_prompt(PromptId.voicePaused), morse: 'STOP'));
      case 'start_camera':
        if (!_pausedByVoice) return;
        _pausedByVoice = false;
        setState(() => _status = _autoStatus);
        await _tell(_prompt(PromptId.voiceResumed), morse: 'OK');
        _startLoop();
        unawaited(_describe(trigger: 'tap'));
      case 'faster' || 'slower':
        final speeds = SpeechSpeed.values;
        final i = AppSettings.speechSpeed.index + (r.intent == 'faster' ? 1 : -1);
        AppSettings.speechSpeed = speeds[i.clamp(0, speeds.length - 1)];
        SettingsStore.save();
        await Speaker.instance.configure(language: AppSettings.language, speed: AppSettings.speechSpeed);
        unawaited(_tell(_prompt(r.intent == 'faster' ? PromptId.voiceFaster : PromptId.voiceSlower)));
      case 'help':
        unawaited(_tell(_prompt(PromptId.voiceHelp), morse: 'HELP'));
      case 'set_language':
        break; // already done above
      default:
        break;
    }
  }

  /// "Speak Arabic", or the user simply spoke Arabic: the whole app switches (and saves it).
  Future<void> _switchLanguage(String code) async {
    AppLanguage? language;
    for (final l in AppLanguage.values) {
      if (l.name == code) language = l;
    }
    if (language == null) return;
    AppSettings.language = language;
    SettingsStore.save(); // the web Settings page shows it too
    await Speaker.instance.configure(language: language, speed: AppSettings.speechSpeed);
    await _tell(_prompt(PromptId.voiceLanguage), morse: 'OK');
  }

  /// A short Morse version of an answer: its first 3 meaningful words.
  /// "The door is on your right, about 3 meters away." -> "DOOR RIGHT 3".
  /// Morse has only A-Z and 0-9, so an Arabic answer becomes "ANS".
  static const _skip = {
    'THE', 'AND', 'YOU', 'YOUR', 'ARE', 'THERE', 'THIS', 'THAT', 'FOR', 'WITH', 'ABOUT', 'AWAY',
    'METER', 'METERS', 'FRONT', 'HAS', 'HAVE', 'WAS', 'ITS', 'LES', 'DES', 'UNE', 'EST', 'VOUS',
  };
  static String _morseForAnswer(String text) {
    final words = text
        .toUpperCase()
        .replaceAll(RegExp(r'[^A-Z0-9 ]'), ' ')
        .split(RegExp(r'\s+'))
        .where((w) => (w.length >= 3 || RegExp(r'^[0-9]+$').hasMatch(w)) && !_skip.contains(w))
        .take(3)
        .toList();
    return words.isEmpty ? 'ANS' : words.join(' ');
  }

  /// A family member opened the Live page on the web: the user always knows (step 6.5d).
  void _familyJoined(String name) {
    if (!mounted) return;
    Haptics.tap();
    unawaited(_tell(LiveShare.joinedSentence(name, AppSettings.language), morse: 'WATCH'));
  }

  /// For the status line: "spoken aloud", "vibrated" or "spoken + vibrated".
  String get _givenBy {
    if (!AppSettings.speaks) return 'vibrated';
    if (AppSettings.vibrationMode) return 'spoken + vibrated';
    return 'spoken aloud';
  }

  /// The short Morse message for a result: the closest object, or the closest
  /// danger for an alert. ("door", "left", 1.6 m) -> "DOOR L 2". Null if nothing found.
  static String? _morseFor(List<DetectedObject> objects, {bool dangerFirst = false}) {
    if (objects.isEmpty) return null;
    var pool = objects;
    if (dangerFirst) {
      final dangers = objects.where((o) => o.hazard).toList();
      if (dangers.isNotEmpty) pool = dangers;
    }
    final closest = pool.reduce((a, b) => a.distanceM <= b.distanceM ? a : b);
    return Morse.shortText(closest.name, closest.position, closest.distanceM);
  }

  // =====================================================================
  // The screen
  // =====================================================================

  @override
  Widget build(BuildContext context) {
    final camera = _camera;
    final cameraOn = camera != null && camera.ready;

    return Scaffold(
      backgroundColor: AppColors.camera,
      body: Stack(
        children: [
          // ---------- The live camera + object boxes. Tap = describe now ----------
          Positioned.fill(
            child: Semantics(
              label: 'Live camera',
              button: true,
              onTap: cameraOn ? _onTap : null, // TalkBack: double-tap = describe now
              onTapHint: 'describe what is in front of you',
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: cameraOn ? _onTap : null,
                // Settings -> To ask a question -> Double-tap the screen (step 6.6)
                onDoubleTap: cameraOn && AppSettings.askMode == AskMode.doubleTap ? _askPressed : null,
                child: cameraOn
                    ? camera!.preview(ObjectOverlay(objects: _objects))
                    : Center(
                        child: Text(
                          _cameraError ?? 'Starting the camera...',
                          textAlign: TextAlign.center,
                          style: AppText.mBody.copyWith(color: AppColors.white),
                        ),
                      ),
              ),
            ),
          ),

          // ---------- Red frame around the screen during a Stop alert ----------
          if (_alertLevel == AlertLevel.stop) const Positioned.fill(child: StopFrame()),

          // ---------- Top: status pill + alert banner ----------
          Positioned(
            left: AppSpace.s4,
            right: AppSpace.s4,
            top: 0,
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.only(top: AppSpace.s2),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        _livePill(cameraOn, camera),
                        const Spacer(),
                        if (kDebugMode) ...[_testQuestionButton(), const SizedBox(width: AppSpace.s2)],
                        _settingsButton(),
                      ],
                    ),
                    if (_alertLevel != null && _alertText != null) ...[
                      const SizedBox(height: AppSpace.s3),
                      AlertBanner(level: _alertLevel!, message: _withoutFirstWord(_alertText!)),
                    ],
                    if (AppSettings.vibrationMode) _morseCard(),
                  ],
                ),
              ),
            ),
          ),

          // ---------- Bottom: the answer sheet ----------
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            // Settings -> To ask a question -> Hold the big button: record while held (step 6.6)
            child: GestureDetector(
              onTap: _repeatLast, // tap the answer = hear it again (the Ask button keeps its own tap)
              onLongPressStart: AppSettings.askMode == AskMode.holdButton ? (_) => _startQuestion(autoStop: false) : null,
              onLongPressEnd: AppSettings.askMode == AskMode.holdButton ? (_) => _finishQuestion() : null,
              child: AnswerSheet(
                text: _text,
                status: _status,
                onAsk: _askPressed, // a simple tap works in every mode
                onRepeat: _repeatLast, // TalkBack: double-tap the answer = hear it again
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Debug builds only: "ask the recorded test question" (see _askTestQuestion).
  /// It never appears in the real app (release build).
  Widget _testQuestionButton() {
    return Semantics(
      button: true,
      label: 'Test question',
      onTap: _askTestQuestion,
      excludeSemantics: true,
      child: SizedBox(
        width: 56,
        height: 56,
        child: Material(
          color: AppColors.sun,
          borderRadius: BorderRadius.circular(18),
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: _askTestQuestion,
            child: const Icon(Icons.science_outlined, color: AppColors.navy, size: 30),
          ),
        ),
      ),
    );
  }

  /// Design screen 5: the Settings button (top right).
  Widget _settingsButton() {
    return Semantics(
      button: true,
      label: 'Settings',
      onTap: _openSettings, // TalkBack double-tap goes straight to the action (step 6.12)
      excludeSemantics: true,
      child: SizedBox(
        width: 56,
        height: 56,
        child: Material(
          color: AppColors.white,
          borderRadius: BorderRadius.circular(18),
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: _openSettings,
            child: const Icon(AppIcons.settings, color: AppColors.navy, size: 28),
          ),
        ),
      ),
    );
  }

  /// Vibration mode: the message being vibrated, letter by letter (design: Morse display).
  /// For low-vision users and for a helper who follows along.
  Widget _morseCard() {
    return ValueListenableBuilder<MorseNow>(
      valueListenable: MorseTeller.instance.now,
      builder: (context, now, _) {
        if (now.text.isEmpty) return const SizedBox.shrink();
        return Container(
          margin: const EdgeInsets.only(top: AppSpace.s3),
          padding: const EdgeInsets.all(AppSpace.s3),
          decoration: BoxDecoration(
            color: AppColors.white,
            borderRadius: BorderRadius.circular(AppRadius.lg),
          ),
          child: MorseDisplay(text: now.text, currentIndex: now.index),
        );
      },
    );
  }

  /// Pauses the photos, the voice and the vibrations while Settings is open,
  /// then applies the new settings.
  Future<void> _openSettings() async {
    _stopLoop();
    await _voice?.pause(); // Settings listens for itself (step 6.14)
    await Speaker.instance.stop();
    await MorseTeller.instance.stop();
    if (!mounted) return;
    final signOut = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => const SettingsScreen()),
    );
    if (!mounted) return;
    if (signOut == true) {
      SessionStore.end();
      await AuthService.signOut(); // the start router shows the Sign in screen
      return;
    }
    setState(() => _status = _autoStatus); // e.g. "Auto · every 3 seconds"
    await _switchCameraKind(); // step 6.20b: "Live video" turned on or off
    if (!mounted) return;
    _startLoop();
    if (AppSettings.voiceControl) {
      _startVoice();
    } else {
      unawaited(_voice?.dispose()); // turned off in Settings
      _voice = null;
      Speaker.instance.listenGap = Duration.zero; // no need to leave silences
    }
  }

  Widget _livePill(bool cameraOn, PhoneCamera? camera) {
    if (camera == null || !camera.isLive) return _pill(cameraOn, cameraOn ? 'Live · camera on' : 'Camera off');
    // Step 6.20b: say whether the live video really reaches the server.
    return ValueListenableBuilder<bool>(
      valueListenable: camera.streamingNow,
      builder: (context, streaming, _) =>
          _pill(cameraOn, streaming ? 'Live video · streaming' : 'Live · camera on'),
    );
  }

  Widget _pill(bool cameraOn, String label) {
    return Container(
      height: 44,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(
              color: cameraOn ? AppColors.red : AppColors.muted,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: AppSpace.s2),
          Text(
            label,
            style: AppText.mCaption.copyWith(color: AppColors.navy, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }

  /// The banner already shows "Stop" or "Careful" as its title,
  /// so "Stop. Stairs going down..." becomes "Stairs going down...".
  static String _withoutFirstWord(String alertText) {
    final dot = alertText.indexOf('. ');
    return (dot > 0 && dot < 15) ? alertText.substring(dot + 2) : alertText;
  }

  /// "2026-10-24_17-20-05": the session id format from the API contract.
  static String _newSessionId() {
    String two(int n) => n.toString().padLeft(2, '0');
    final t = DateTime.now();
    return '${t.year}-${two(t.month)}-${two(t.day)}_${two(t.hour)}-${two(t.minute)}-${two(t.second)}';
  }
}
