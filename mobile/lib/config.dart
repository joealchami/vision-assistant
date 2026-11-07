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
  static const describeTimeout = Duration(seconds: 15);
  static const askTimeout = Duration(seconds: 8);
  static const sayWaitingAfter = Duration(seconds: 2);

  /// The longest side of the photo sent to the server, in pixels.
  static const photoMaxSide = 640;
}
