import 'package:vibration/vibration.dart';

import '../app_settings.dart';

/// Vibration patterns from the design system.
/// Each pattern means one thing everywhere, so users learn it by feel.
/// Patterns are [wait, vibrate, wait, vibrate, ...] in milliseconds.
///
/// Alerts are ONE long buzz. No Morse letter uses a buzz that long,
/// so in vibration mode an alert is never confused with a letter
/// (the old "3 long" pattern was the letter O).
class Haptics {
  Haptics._();

  static Future<void> _play(List<int> pattern, [List<int> intensities = const []]) async {
    if (!AppSettings.vibrate) return; // "Vibration" is off in Settings
    if (await Vibration.hasVibrator() != true) return;
    await Vibration.vibrate(pattern: pattern, intensities: intensities);
  }

  /// Tap registered (describe now): 1 short.
  static Future<void> tap() => _play([0, 40]);

  /// Listening started (double-tap): 2 short.
  static Future<void> listening() => _play([0, 40, 80, 40]);

  /// Question sent: 1 short.
  static Future<void> sent() => _play([0, 40]);

  /// Careful alert: one 0.8 second buzz.
  static Future<void> careful() => _play([0, 800], [0, 200]);

  /// Stop alert: one 1.5 second buzz, as strong as possible.
  static Future<void> stop() => _play([0, 1500], [0, 255]);

  /// Error or offline: 1 medium.
  static Future<void> error() => _play([0, 500]);
}
