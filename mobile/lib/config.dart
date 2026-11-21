import 'app_settings.dart';

/// App settings that depend on where the app runs.
class AppConfig {
  AppConfig._();

  /// Where Mohamad's server is when nothing else is set:
  /// on the Android emulator, 10.0.2.2 means "this laptop".
  static const defaultServerUrl = 'http://10.0.2.2:8000';

  /// The server address used for every request (step 6.10).
  /// - Empty in Settings: the emulator address above.
  /// - Real phone on the same Wi-Fi / hotspot: the laptop's IP, typed in
  ///   Settings -> "AI server address" on the phone or on the web dashboard,
  ///   e.g. 192.168.1.25 (http:// and :8000 are added by themselves).
  static String get serverUrl {
    final chosen = normalizeServer(AppSettings.serverUrl);
    return chosen.isEmpty ? defaultServerUrl : chosen;
  }

  /// "192.168.1.25" -> "http://192.168.1.25:8000". Returns '' if it is not an address.
  static String normalizeServer(String input) {
    var text = input.trim();
    if (text.isEmpty) return '';
    if (!text.startsWith('http://') && !text.startsWith('https://')) text = 'http://$text';
    final uri = Uri.tryParse(text);
    if (uri == null || uri.host.isEmpty) return '';
    if (uri.hasPort) return '${uri.scheme}://${uri.host}:${uri.port}';
    return uri.scheme == 'http' ? 'http://${uri.host}:8000' : 'https://${uri.host}';
  }

  // Timing from docs/api-contract.md
  static const describeEvery = Duration(seconds: 2);

  /// The contract says 5 s. 10 s leaves room for a laptop CPU (vision takes about 0.7 s).
  static const describeTimeout = Duration(seconds: 10);

  /// The contract says 8 s. Whisper "small" takes about 12 s on Joe's laptop
  /// ("base" about half), so 45 s leaves room for a slow laptop.
  static const askTimeout = Duration(seconds: 45);

  static const sayWaitingAfter = Duration(seconds: 2);

  /// The longest side of the photo sent to the server, in pixels.
  static const photoMaxSide = 640;
}
