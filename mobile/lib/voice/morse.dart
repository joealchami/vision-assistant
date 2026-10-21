import 'dart:async';

import 'package:vibration/vibration.dart';

/// Vibration mode: for users who cannot see or hear.
///
/// Each letter has its own vibration (Morse code):
///   short buzz = dot, long buzz = dash (3 times longer).
/// Alerts start with ONE long buzz (0.8 s or 1.5 s). No letter uses a buzz
/// that long, so an alert is never confused with a word.

/// One "unit" is the length of a dot. Everything else is measured in units:
/// dash = 3, gap inside a letter = 1, gap between letters = 3, between words = 7.
enum MorseSpeed {
  slow(200),
  normal(140),
  fast(90);

  const MorseSpeed(this.unitMs);
  final int unitMs;
}

enum MorseAlert { stop, careful }

class Morse {
  Morse._();

  static const Map<String, String> codes = {
    'A': '.-', 'B': '-...', 'C': '-.-.', 'D': '-..', 'E': '.', 'F': '..-.',
    'G': '--.', 'H': '....', 'I': '..', 'J': '.---', 'K': '-.-', 'L': '.-..',
    'M': '--', 'N': '-.', 'O': '---', 'P': '.--.', 'Q': '--.-', 'R': '.-.',
    'S': '...', 'T': '-', 'U': '..-', 'V': '...-', 'W': '.--', 'X': '-..-',
    'Y': '-.--', 'Z': '--..',
    '0': '-----', '1': '.----', '2': '..---', '3': '...--', '4': '....-',
    '5': '.....', '6': '-....', '7': '--...', '8': '---..', '9': '----.',
  };

  /// The code of one character, e.g. 'O' -> '---'. Null if it has none.
  static String? codeOf(String char) => codes[char.toUpperCase()];

  /// How a code is read aloud or shown to a helper: '---' -> 'long · long · long'.
  static String describe(String code) =>
      code.split('').map((s) => s == '.' ? 'short' : 'long').join(' · ');

  /// Short message for vibration mode, built from the closest object:
  /// ("Door", "right", 3.0) -> "DOOR R 3".
  /// The server will send this ready-made as `short_text`; this is the fallback.
  static String shortText(String name, String position, double distanceM) {
    final side = switch (position) {
      'left' => 'L',
      'right' => 'R',
      _ => 'C',
    };
    final distance = distanceM.round().clamp(0, 9);
    return '${name.toUpperCase()} $side $distance';
  }
}

/// Plays text as vibrations, letter by letter.
/// [onLetter] is called with the index of the letter being vibrated,
/// so the screen can highlight it. It is called with -1 at the end.
class MorseVibrator {
  MorseVibrator._();
  static final MorseVibrator instance = MorseVibrator._();

  int _token = 0;
  bool _playing = false;

  bool get isPlaying => _playing;

  /// Stops at once (for example when an alert must interrupt a word).
  Future<void> stop() async {
    _token++;
    _playing = false;
    await Vibration.cancel();
  }

  Future<void> play(
    String text, {
    MorseSpeed speed = MorseSpeed.slow,
    MorseAlert? alert,
    void Function(int index)? onLetter,
  }) async {
    final myToken = ++_token;
    _playing = true;
    final unit = speed.unitMs;

    // On an emulator there is no vibrator: the timing still runs,
    // so the screen can still be tested.
    final canVibrate = await Vibration.hasVibrator() == true;

    if (alert != null) {
      final ms = alert == MorseAlert.stop ? 1500 : 800;
      if (canVibrate) await Vibration.vibrate(duration: ms, amplitude: 255);
      await Future.delayed(Duration(milliseconds: ms + unit * 7));
      if (myToken != _token) return;
    }

    final upper = text.toUpperCase();
    for (var i = 0; i < upper.length; i++) {
      if (myToken != _token) return;
      final char = upper[i];

      if (char == ' ') {
        // 3 units already waited after the last letter + 4 = 7 between words.
        await Future.delayed(Duration(milliseconds: unit * 4));
        continue;
      }

      final code = Morse.codeOf(char);
      if (code == null) continue;
      onLetter?.call(i);

      // Pattern = [wait, vibrate, wait, vibrate, ...] in milliseconds.
      final pattern = <int>[];
      for (var s = 0; s < code.length; s++) {
        pattern.add(s == 0 ? 0 : unit); // gap inside the letter
        pattern.add(code[s] == '.' ? unit : unit * 3); // dot or dash
      }
      final total = pattern.fold<int>(0, (sum, ms) => sum + ms);

      if (canVibrate) await Vibration.vibrate(pattern: pattern);
      await Future.delayed(Duration(milliseconds: total + unit * 3)); // + gap between letters
    }

    if (myToken == _token) {
      _playing = false;
      onLetter?.call(-1);
    }
  }
}
