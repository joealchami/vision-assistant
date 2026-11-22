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
        final db = level.current;
        // About -35 dB and louder = someone is speaking (the emulator's laptop mic is quiet).
        // Voice control (ignoreNoise): the background level is learned all the time
        // (fan, TV, street), and only a sound 15 dB louder than it, and at least
        // -30 dB, is a voice: someone talking close to the phone.
        var threshold = -35.0;
        if (ignoreNoise) {
          final noise = _noise;
          _noise = noise == null ? db : (db < noise ? db : noise + (db - noise) * 0.03);
          threshold = math.max(-30.0, _noise! + 15);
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
