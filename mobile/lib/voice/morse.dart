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

  /// Short Morse words for the 18 things the AI knows (step 6.3b).
  /// Every letter takes time to feel, so long names are shortened:
  /// "TRAFFIC LIGHT" (13 letters) becomes "LIGHT", "MOTORCYCLE" becomes "MOTO".
  /// The user learns this list once (it is also on the practice screen, step 6.3c).
  static const Map<String, String> shortNames = {
    'person': 'PERS',
    'chair': 'CHAIR',
    'table': 'TABLE',
    'door': 'DOOR',
    'stairs': 'STAIR',
    'car': 'CAR',
    'bus': 'BUS',
    'truck': 'TRUCK',
    'motorcycle': 'MOTO',
    'bicycle': 'BIKE',
    'pole': 'POLE',
    'tree': 'TREE',
    'bench': 'BENCH',
    'bin': 'BIN',
    'traffic light': 'LIGHT',
    'couch': 'SOFA',
    'sign': 'SIGN',
    'cone': 'CONE',
  };

  /// The short Morse word for an object name: "traffic light" -> "LIGHT".
  /// A name that is not in the list (a new class later) keeps only its
  /// first 5 letters, without spaces: "fire hydrant" -> "FIREH".
  static String shortName(String name) {
    final known = shortNames[name.trim().toLowerCase()];
    if (known != null) return known;
    final letters = name.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
    return letters.length <= 5 ? letters : letters.substring(0, 5);
  }

  /// Short message for vibration mode, built from the closest object:
  /// ("door", "right", 3.0) -> "DOOR R 3", ("traffic light", "center", 4.6) -> "LIGHT C 5".
  /// Side: L = left, C = center (ahead), R = right. Distance in meters, 0 to 9.
  /// The server may send this ready-made as `short_text` later; this is the fallback.
  static String shortText(String name, String position, double distanceM) {
    final side = switch (position) {
      'left' => 'L',
      'right' => 'R',
      _ => 'C',
    };
    final distance = distanceM.round().clamp(0, 9);
    return '${shortName(name)} $side $distance';
  }

  /// How long [text] takes to vibrate at [speed], in milliseconds
  /// (dot = 1 unit, dash = 3, gap inside a letter = 1, between letters = 3, between words = 7).
  /// Used by the Morse screen in step 6.3c to show how long a message lasts.
  static int durationMs(String text, MorseSpeed speed) {
    var units = 0;
    final upper = text.toUpperCase();
    for (var i = 0; i < upper.length; i++) {
      if (upper[i] == ' ') {
        units += 4; // 3 already counted after the last letter + 4 = 7
        continue;
      }
      final code = codeOf(upper[i]);
      if (code == null) continue;
      for (var s = 0; s < code.length; s++) {
        units += (code[s] == '.' ? 1 : 3) + (s == 0 ? 0 : 1);
      }
      units += 3; // gap after the letter
    }
    return units * speed.unitMs;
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
