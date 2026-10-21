import 'package:vibration/vibration.dart';

/// Vibration patterns from the design system.
/// Each pattern means one thing everywhere, so users learn it by feel.
/// Patterns are [wait, vibrate, wait, vibrate, ...] in milliseconds.
class Haptics {
  Haptics._();

  static Future<void> _play(List<int> pattern, [List<int> intensities = const []]) async {
    if (await Vibration.hasVibrator() != true) return;
    await Vibration.vibrate(pattern: pattern, intensities: intensities);
  }

  /// Tap registered (describe now): 1 short.
  static Future<void> tap() => _play([0, 40]);

  /// Listening started (double-tap): 2 short.
  static Future<void> listening() => _play([0, 40, 80, 40]);

  /// Question sent: 1 short.
  static Future<void> sent() => _play([0, 40]);

  /// Careful alert: 2 long.
  static Future<void> careful() => _play([0, 300, 150, 300]);

  /// Stop alert: 3 long and strong, played twice.
  static Future<void> stop() => _play(
        [0, 500, 150, 500, 150, 500, 400, 500, 150, 500, 150, 500],
        [0, 255, 0, 255, 0, 255, 0, 255, 0, 255, 0, 255],
      );

  /// Error or offline: 1 long.
  static Future<void> error() => _play([0, 500]);
}
