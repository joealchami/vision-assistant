/// App settings that depend on where the app runs.
/// Moving from the emulator to a real phone? Change ONLY [serverUrl].
class AppConfig {
  AppConfig._();

  /// Where Mohamad's server is.
  /// - Android emulator: 10.0.2.2 means "this laptop".
  /// - Real phone on the same Wi-Fi: the laptop's IP, e.g. http://192.168.1.25:8000
  static const serverUrl = 'http://10.0.2.2:8000';

  // Timing from docs/api-contract.md
  static const describeEvery = Duration(seconds: 2);

  /// The contract says 5 s. 10 s leaves room for a laptop CPU (vision takes about 0.7 s).
  static const describeTimeout = Duration(seconds: 10);

  /// The contract says 8 s. Whisper "small" takes about 12 s on Joe's laptop,
  /// so 25 s for now. Back to about 8 s with Whisper "base" or a faster laptop.
  static const askTimeout = Duration(seconds: 45);

  static const sayWaitingAfter = Duration(seconds: 2);

  /// The longest side of the photo sent to the server, in pixels.
  static const photoMaxSide = 640;
}
