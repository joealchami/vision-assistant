import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';

import 'voice_prompts.dart';

/// Order of importance. A higher one may interrupt a lower one.
enum SpeechPriority { description, answer, alert }

/// Speaking speed options from Settings.
enum SpeechSpeed {
  slow(0.4),
  normal(0.5),
  fast(0.6);

  const SpeechSpeed(this.rate);
  final double rate; // flutter_tts rate, 0.0 to 1.0
}

/// One shared voice for the whole app, following the speaking rules:
/// 1. An alert interrupts anything. An answer interrupts a description.
/// 2. An automatic description never interrupts anything.
/// 3. A description that is the same as the last one is not repeated.
class Speaker {
  Speaker._();
  static final Speaker instance = Speaker._();

  final FlutterTts _tts = FlutterTts();
  SpeechPriority? _current;
  String? _lastDescription;
  String? _lastSpoken;
  int _token = 0;
  int _count = 0; // how many sentences were started (voice control, step 6.14)

  bool get isSpeaking => _current != null;

  /// Goes up each time the app starts saying something. Voice control throws
  /// away a recording made while this changed: it would contain the app's own voice.
  int get spokenCount => _count;

  /// True while the user is talking to the app (voice control): descriptions
  /// wait, so the app does not talk over the user. Alerts are still spoken.
  bool quiet = false;

  /// Step 6.22: with voice control on, the app stays silent this long after it spoke
  /// before saying a new DESCRIPTION, so the user has time to talk. In a busy place
  /// (people moving) the app described non-stop and voice control never got a silent
  /// moment to listen. Alerts and answers are never delayed.
  Duration listenGap = Duration.zero;
  DateTime? _endedAt;
  String? get lastSpoken => _lastSpoken;

  Future<void> configure({required AppLanguage language, SpeechSpeed speed = SpeechSpeed.normal}) async {
    final locale = switch (language) {
      AppLanguage.en => 'en-US',
      AppLanguage.ar => 'ar-SA',
      AppLanguage.fr => 'fr-FR',
    };
    await _tts.setLanguage(locale);
    await _tts.setSpeechRate(speed.rate);
    await _tts.awaitSpeakCompletion(true);
  }

  /// Speaks [text] if the priority rules allow it.
  /// Returns true when it was spoken, false when it was skipped.
  Future<bool> say(String text, {SpeechPriority priority = SpeechPriority.description}) async {
    if (priority == SpeechPriority.description) {
      if (quiet) return false; // the user is talking to the app
      if (isSpeaking) return false; // never interrupt
      if (text == _lastDescription) return false; // scene has not changed
      final ended = _endedAt;
      if (listenGap > Duration.zero && ended != null && DateTime.now().difference(ended) < listenGap) {
        return false; // leave the user time to talk (step 6.22); the next photo says it
      }
      _lastDescription = text;
    } else if (_current != null && _current!.index > priority.index) {
      return false; // something more important is being spoken
    }

    if (isSpeaking) await _tts.stop();

    final myToken = ++_token;
    _count++;
    _current = priority;
    _lastSpoken = text;
    // Step 6.23: if the phone's voice never says "finished" (it happens when another app
    // takes the sound), the app would think it is still talking, and voice control would
    // wait forever. After a generous time, it counts as finished.
    final longest = Duration(seconds: 6 + text.length ~/ 6);
    await _tts.speak(text).timeout(longest, onTimeout: () {
      debugPrint('Vision Assistant: the voice did not say "finished" after ${longest.inSeconds} s');
      return null;
    });
    if (myToken == _token) {
      _current = null; // only the latest speech clears the state
      _endedAt = DateTime.now();
    }
    return true;
  }

  /// "Shake to repeat": says the last thing again, even if it was a description.
  Future<void> repeatLast(AppLanguage language) async {
    final last = _lastSpoken;
    if (last == null) return;
    await say(
      VoicePrompts.get(PromptId.repeat, language, {'text': last}),
      priority: SpeechPriority.answer,
    );
  }

  Future<void> stop() async {
    _token++;
    _current = null;
    _endedAt = DateTime.now();
    await _tts.stop();
  }
}
