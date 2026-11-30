import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../config.dart';

/// Step 6.23: the app's own messages ("Vision Assistant: ...") are also sent to the AI
/// server every few seconds, which prints them in its terminal as "PHONE ...". So a
/// problem on the phone (voice control not hearing, live video not connecting) can be
/// seen on the laptop, without a USB cable. Only these short technical lines are sent,
/// to our own server on the same Wi-Fi; nothing is stored.
class RemoteLog {
  RemoteLog._();

  static final List<String> _lines = [];
  static bool _sending = false;
  static Timer? _timer;

  static void install() {
    if (_timer != null) return;
    final original = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) {
      original(message, wrapWidth: wrapWidth);
      if (message != null && message.startsWith('Vision Assistant')) _add(message);
    };
    _timer = Timer.periodic(const Duration(seconds: 3), (_) => unawaited(_flush()));
  }

  static void _add(String line) {
    if (_lines.length >= 300) _lines.removeAt(0); // server away for long: keep the newest
    final now = DateTime.now();
    String two(int n) => n.toString().padLeft(2, '0');
    _lines.add('${two(now.hour)}:${two(now.minute)}:${two(now.second)} '
        '${line.replaceFirst('Vision Assistant: ', '')}');
  }

  static Future<void> _flush() async {
    if (_sending || _lines.isEmpty) return;
    final batch = List<String>.of(_lines);
    _lines.clear();
    _sending = true;
    try {
      await http
          .post(
            Uri.parse('${AppConfig.serverUrl}/debug/log'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'lines': batch}),
          )
          .timeout(const Duration(seconds: 5));
    } catch (_) {
      // The server is not there: these lines are lost, the app goes on.
    } finally {
      _sending = false;
    }
  }
}
