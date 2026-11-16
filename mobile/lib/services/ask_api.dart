import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../config.dart';
import 'describe_api.dart';

/// The server's answer to a spoken question (POST /ask in docs/api-contract.md).
class AskResult {
  const AskResult({
    required this.question,
    required this.text,
    required this.understood,
    required this.reason,
    this.serverMs,
  });

  final String question; // what Whisper heard: "Where is the door?"
  final String text; // the answer to speak: "The door is on your right, about 3 meters away."
  final bool understood;
  final String? reason; // null, "no_speech", "not_understood", "bad_photo"
  final int? serverMs; // timing_ms.total: listening + looking on the server (step 6.8)

  factory AskResult.fromJson(Map<String, dynamic> json) => AskResult(
        question: json['question'] as String? ?? '',
        text: json['text'] as String? ?? '',
        understood: json['understood'] as bool? ?? false,
        reason: json['reason'] as String?,
        serverMs: ((json['timing_ms'] as Map<String, dynamic>?)?['total'] as num?)?.round(),
      );
}

/// Sends a spoken question + the photo taken at that moment to Mohamad's /ask (step 6.6).
/// Same rules as DescribeApi: a new connection each time, and problems become [ServerProblem].
class AskApi {
  AskApi._();

  static final http.Client _client = http.Client();

  static Future<AskResult> ask({
    required Uint8List photo,
    required Uint8List audio, // .m4a (AAC) from QuestionRecorder
    required String language, // "en", "ar" or "fr"
    required String sessionId,
  }) async {
    final request = http.MultipartRequest('POST', Uri.parse('${AppConfig.serverUrl}/ask'))
      ..fields['language'] = language
      ..fields['session_id'] = sessionId
      ..files.add(http.MultipartFile.fromBytes('image', photo, filename: 'photo.jpg'))
      ..files.add(http.MultipartFile.fromBytes('audio', audio, filename: 'question.m4a'))
      ..persistentConnection = false;

    final http.Response response;
    try {
      response = await () async {
        final streamed = await _client.send(request);
        return http.Response.fromStream(streamed);
      }()
          .timeout(AppConfig.askTimeout);
    } on TimeoutException {
      throw ServerProblem(
        ServerProblemKind.notReachable,
        'No answer to the question in ${AppConfig.askTimeout.inSeconds} seconds',
      );
    } catch (e) {
      throw ServerProblem(ServerProblemKind.notReachable, e.toString());
    }

    final body = utf8.decode(response.bodyBytes);
    switch (response.statusCode) {
      case 200:
        return AskResult.fromJson(jsonDecode(body) as Map<String, dynamic>);
      case 400:
        throw ServerProblem(ServerProblemKind.badPhoto, body); // bad photo or bad audio
      case 503:
        throw ServerProblem(ServerProblemKind.busy, body);
      default:
        throw ServerProblem(ServerProblemKind.notReachable, 'HTTP ${response.statusCode}: $body');
    }
  }
}
