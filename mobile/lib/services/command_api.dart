import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../config.dart';
import 'describe_api.dart';

/// What the server understood from something the user said (POST /command, step 6.14).
class CommandResult {
  const CommandResult({
    required this.heard,
    required this.language,
    required this.languageChanged,
    required this.intent,
    required this.value,
    required this.text,
  });

  final String heard; // what Whisper heard: "speak Arabic", "وين الباب"
  final String language; // the language the user spoke: "en" | "ar" | "fr"
  final bool languageChanged; // the user speaks another language than the app: switch to it

  /// start_camera | stop_camera | repeat | open_settings | close_settings |
  /// set_language | faster | slower | help | question | none
  final String intent;
  final String? value; // set_language: "en" | "ar" | "fr"
  final String text; // question: the answer to speak

  bool get ignore => intent == 'none';

  factory CommandResult.fromJson(Map<String, dynamic> json) => CommandResult(
        heard: json['heard'] as String? ?? '',
        language: json['language'] as String? ?? 'en',
        languageChanged: json['language_changed'] as bool? ?? false,
        intent: json['intent'] as String? ?? 'none',
        value: json['value'] as String?,
        text: json['text'] as String? ?? '',
      );
}

class CommandApi {
  CommandApi._();

  static final http.Client _client = http.Client();

  static Future<CommandResult> send({
    required Uint8List audio,
    required String language,
    required String screen, // "start" | "live" | "settings"
    required String sessionId,
    Uint8List? photo, // live screen: so a question can be answered
  }) async {
    final request = http.MultipartRequest('POST', Uri.parse('${AppConfig.serverUrl}/command'))
      ..fields['language'] = language
      ..fields['session_id'] = sessionId
      ..fields['screen'] = screen
      ..files.add(http.MultipartFile.fromBytes('audio', audio, filename: 'speech.m4a'))
      ..persistentConnection = false;
    if (photo != null) request.files.add(http.MultipartFile.fromBytes('image', photo, filename: 'photo.jpg'));

    final http.Response response;
    try {
      response = await () async {
        final streamed = await _client.send(request);
        return http.Response.fromStream(streamed);
      }()
          .timeout(AppConfig.askTimeout);
    } on TimeoutException {
      throw const ServerProblem(ServerProblemKind.notReachable, 'No answer to the voice command in time');
    } catch (e) {
      throw ServerProblem(ServerProblemKind.notReachable, e.toString());
    }
    final body = utf8.decode(response.bodyBytes);
    if (response.statusCode == 200) {
      return CommandResult.fromJson(jsonDecode(body) as Map<String, dynamic>);
    }
    throw ServerProblem(
      response.statusCode == 503 ? ServerProblemKind.busy : ServerProblemKind.notReachable,
      'HTTP ${response.statusCode}: $body',
    );
  }
}
