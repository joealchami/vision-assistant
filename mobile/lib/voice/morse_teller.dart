import 'package:flutter/foundation.dart';

import '../app_settings.dart';
import 'morse.dart';
import 'speaker.dart';

/// What is being vibrated now: the message and the letter (-1 = none).
/// The live screen listens to it to show the letters (MorseDisplay).
class MorseNow {
  const MorseNow(this.text, this.index);
  final String text; // "DOOR L 2"
  final int index; // letter vibrating now, -1 = none
}

/// Vibration mode (step 6.3): gives messages in Morse, with the SAME rules as the voice:
/// 1. An alert interrupts anything. An answer interrupts a description.
/// 2. An automatic description never interrupts anything.
/// 3. A description that is the same as the last one is not repeated.
/// (Speaker does the same for speech, so voice and vibration behave alike.)
class MorseTeller {
  MorseTeller._();
  static final MorseTeller instance = MorseTeller._();

  /// The message and letter now. The screen rebuilds when it changes.
  final ValueNotifier<MorseNow> now = ValueNotifier(const MorseNow('', -1));

  SpeechPriority? _current;
  String? _lastDescription;
  int _token = 0;

  bool get isPlaying => _current != null;

  /// Vibrates [text] in Morse if the priority rules allow it.
  /// [alert] adds one long buzz first (Stop 1.5 s, Careful 0.8 s).
  /// Returns true when it was vibrated, false when it was skipped.
  Future<bool> tell(
    String text, {
    SpeechPriority priority = SpeechPriority.description,
    MorseAlert? alert,
  }) async {
    if (priority == SpeechPriority.description) {
      if (isPlaying) return false; // never interrupt
      if (text == _lastDescription) return false; // scene has not changed
      _lastDescription = text;
    } else if (_current != null && _current!.index > priority.index) {
      return false; // something more important is being vibrated
    }

    if (isPlaying) await MorseVibrator.instance.stop();

    final myToken = ++_token;
    _current = priority;
    // On the emulator there is no motor: this line shows what would be felt.
    debugPrint('Vision Assistant: morse "$text"${alert == null ? '' : ' after a ${alert.name} buzz'}');
    now.value = MorseNow(text, -1);

    await MorseVibrator.instance.play(
      text,
      speed: AppSettings.morseSpeed,
      alert: alert,
      onLetter: (i) {
        if (myToken == _token) now.value = MorseNow(text, i);
      },
    );
    if (myToken == _token) _current = null; // only the latest message clears the state
    return true;
  }

  /// Clears the letters on the screen, only if nothing is being vibrated.
  /// Used when the AI found nothing, so the card does not keep an old message.
  void clearIfIdle() {
    if (!isPlaying) now.value = const MorseNow('', -1);
  }

  /// Stops at once and clears the letters on the screen.
  Future<void> stop() async {
    _token++;
    _current = null;
    now.value = const MorseNow('', -1);
    await MorseVibrator.instance.stop();
  }
}
