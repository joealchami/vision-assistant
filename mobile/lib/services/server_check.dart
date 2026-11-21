import 'dart:async';

import 'package:http/http.dart' as http;

/// "Is the AI server there?" (step 6.10): GET /health on an address,
/// used by the Test button in Settings. Never throws.
class ServerCheck {
  ServerCheck._();

  static Future<bool> reachable(String serverUrl) async {
    try {
      final response = await http.get(Uri.parse('$serverUrl/health')).timeout(const Duration(seconds: 5));
      return response.statusCode == 200;
    } catch (_) {
      return false;
    }
  }
}
