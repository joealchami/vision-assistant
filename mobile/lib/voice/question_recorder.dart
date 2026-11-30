import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:record/record.dart';

/// Records the user's spoken question (step 6.6).
///
/// The sound is saved as a small .m4a file (AAC, 16 kHz, mono: what Whisper
/// needs), read into memory, then deleted from the phone at once.
///
/// With [autoStop], it stops by itself:
///   - 1.5 s of silence after the user spoke, or
///   - 6 s without hearing anything, or
///   - 10 s in total (a question is short).
class QuestionRecorder {
  final AudioRecorder _recorder = AudioRecorder();
  StreamSubscription<Amplitude>? _levels;
  Timer? _maxTimer;
  String? _path;
  bool _heardVoice = false;
  DateTime _lastVoice = DateTime.now();
  double? _noise; // the room's background level, in dB (voice control, step 6.14)
  int _voicePieces = 0; // how many 200 ms pieces had a voice
  int _levelsSeen = 0; // step 6.23: to print the microphone level every 2 s

  bool get isRecording => _path != null;

  /// Did the last recording contain a voice? (voice control sends only those, step 6.14)
  bool get heardVoice => _heardVoice;

  /// How long a voice was heard in the last recording (about), in milliseconds.
  int get voiceMs => _voicePieces * 200;

  /// Starts recording. Returns false if the microphone is not allowed.
  Future<bool> start({
    required bool autoStop,
    required VoidCallback onAutoStop,
    VoidCallback? onVoiceStart,
    Duration silence = const Duration(milliseconds: 1500), // this much quiet after speaking = finished
    bool ignoreNoise = false, // voice control: only a sound clearly louder than the room counts
  }) async {
    if (!await _recorder.hasPermission()) return false;
    final path = '${Directory.systemTemp.path}/question_${DateTime.now().millisecondsSinceEpoch}.m4a';
    await _recorder.start(
      const RecordConfig(encoder: AudioEncoder.aacLc, sampleRate: 16000, numChannels: 1, bitRate: 64000),
      path: path,
    );
    _path = path;
    _heardVoice = false;
    _voicePieces = 0;
    final started = DateTime.now();
    _lastVoice = started;

    if (autoStop) {
      _maxTimer = Timer(const Duration(seconds: 10), onAutoStop);
      _levels = _recorder.onAmplitudeChanged(const Duration(milliseconds: 200)).listen((level) {
        final now = DateTime.now();
        // Step 6.25: the FIRST reading of a starting microphone can be -Infinity (no sound
        // at all yet). It was taken as the background level, the sums gave NaN ("not a
        // number"), the bar became NaN and no voice was EVER above it: voice control heard
        // nothing until the page was closed. Such a reading now counts as silence, and it is
        // never learned as the background.
        final noSound = !level.current.isFinite;
        final db = noSound ? -160.0 : level.current;
        if (_noise != null && !_noise!.isFinite) _noise = null;
        // About -35 dB and louder = someone is speaking (the emulator's laptop mic is quiet).
        // Voice control (ignoreNoise): the background level is learned all the time
        // (fan, TV, street), and only a sound clearly louder than it is a voice: someone
        // talking close to the phone. Step 6.22: in a noisy hall the background was so
        // loud that a normal voice never counted, so the margin is 12 dB (was 15) and the
        // bar never goes above -20 dB (a voice close to the phone is louder than that).
        var threshold = -35.0;
        if (ignoreNoise) {
          final noise = _noise;
          if (!noSound) {
            _noise = noise == null ? db : (db < noise ? db : noise + (db - noise) * 0.03);
          }
          // A voice must be 12 dB above the background, and the bar stays between -34 and
          // -26 dB (a voice close to the phone is about -25 to -3 dB, measured on the A16).
          final background = _noise ?? -60.0;
          threshold = math.min(-26.0, math.max(-34.0, background + 12));
          // Step 6.23: what the microphone hears, every 2 s (shown in the server terminal).
          if (_levelsSeen++ % 10 == 0) {
            debugPrint('Vision Assistant: mic ${db.toStringAsFixed(0)} dB · background '
                '${background.toStringAsFixed(0)} dB · a voice must be above ${threshold.toStringAsFixed(0)} dB');
          }
        }
        if (db > threshold) {
          _voicePieces++;
          if (!_heardVoice) onVoiceStart?.call(); // the first sound of a voice (voice control, step 6.14)
          _heardVoice = true;
          _lastVoice = now;
        }
        final silentFor = now.difference(_lastVoice);
        if (_heardVoice && silentFor > silence) onAutoStop();
        if (!_heardVoice && now.difference(started) > const Duration(seconds: 6)) onAutoStop();
      });
    }
    debugPrint('Vision Assistant: listening (auto stop: $autoStop)');
    return true;
  }

  /// Stops and returns the recording (null if nothing was recorded).
  Future<Uint8List?> stop() async {
    _maxTimer?.cancel();
    _maxTimer = null;
    await _levels?.cancel();
    _levels = null;
    final path = _path;
    _path = null;
    if (path == null) return null;
    try {
      final saved = await _recorder.stop() ?? path;
      final file = File(saved);
      final bytes = await file.readAsBytes();
      unawaited(file.delete().then((_) {}, onError: (_) {})); // privacy: no recording stays on the phone
      debugPrint('Vision Assistant: question recorded (${bytes.length} bytes, voice heard: $_heardVoice)');
      return bytes.isEmpty ? null : bytes;
    } catch (e) {
      debugPrint('Vision Assistant: recording problem $e');
      return null;
    }
  }

  Future<void> dispose() async {
    await stop();
    await _recorder.dispose();
  }
}
