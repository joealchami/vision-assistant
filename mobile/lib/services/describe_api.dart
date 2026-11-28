import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../config.dart';
import '../widgets/alert_banner.dart';
import '../widgets/object_overlay.dart';

/// The server's answer to one photo (POST /describe in docs/api-contract.md).
class DescribeResult {
  const DescribeResult({
    required this.text,
    required this.sceneChanged,
    required this.alertLevel,
    required this.alertText,
    required this.objects,
    this.rawObjects = const [],
    this.serverMs,
    this.photoProblem,
    this.faces,
  });

  final String text; // "A door on your right, about 3 meters away."
  final bool sceneChanged; // false = same scene as the last photo
  final AlertLevel? alertLevel; // null = no danger
  final String? alertText; // "Stop. Stairs going down, about 1 meter ahead."
  final List<DetectedObject> objects; // drawn on the camera image

  /// The objects exactly as the server sent them (name, position, distance_m,
  /// box [left, top, right, bottom] as fractions, hazard). Sent as they are to
  /// the web Live page so it can draw the boxes too (step 6.5e).
  final List<Map<String, dynamic>> rawObjects;

  /// How long the AI took on the server (timing_ms.total), for the web Stats page (step 6.8).
  final int? serverMs;

  /// Set when the photo itself is the problem (finger on the lens, too dark,
  /// blurry): the text is advice, not a description. Morse says "BLUR" (step 6.8).
  /// Needs the server field "photo_problem"; without it the app works as before.
  final String? photoProblem;

  /// Where the faces are, [left, top, right, bottom] as fractions (step 6.15).
  /// null = the server did not check (an old server): then no picture is saved.
  final List<List<double>>? faces;

  /// The same result without the alert ("Obstacle alerts" off in Settings).
  DescribeResult withoutAlert() => DescribeResult(
        text: text,
        sceneChanged: sceneChanged,
        alertLevel: null,
        alertText: null,
        objects: objects,
        rawObjects: rawObjects,
        serverMs: serverMs,
        photoProblem: photoProblem,
        faces: faces,
      );

  /// Until the server sends "photo_problem": a bad photo (too dark, finger on
  /// the lens, blurry) is answered with NO objects and WITHOUT running depth
  /// (timing_ms.depth = 0). A real "nothing in front of you" always runs depth.
  static String? _photoProblemFrom(List<dynamic> objects, Map<String, dynamic>? timing) {
    if (objects.isNotEmpty || timing == null) return null;
    final depthMs = timing['depth'];
    return depthMs is num && depthMs == 0 ? 'photo' : null;
  }

  factory DescribeResult.fromJson(Map<String, dynamic> json) {
    final alert = json['alert'] as Map<String, dynamic>?;
    final objects = (json['objects'] as List? ?? const []);
    final timing = json['timing_ms'] as Map<String, dynamic>?;
    return DescribeResult(
      text: json['text'] as String,
      sceneChanged: json['scene_changed'] as bool? ?? true,
      alertLevel: alert == null ? null : (alert['level'] == 'stop' ? AlertLevel.stop : AlertLevel.careful),
      alertText: alert?['text'] as String?,
      objects: [
        for (final o in objects) DetectedObject.fromJson(o as Map<String, dynamic>),
      ],
      rawObjects: [
        for (final o in objects) Map<String, dynamic>.from(o as Map),
      ],
      serverMs: (timing?['total'] as num?)?.round(),
      photoProblem: json['photo_problem'] as String? ?? _photoProblemFrom(objects, timing),
      faces: json['faces'] is List
          ? [
              for (final f in json['faces'] as List)
                if (f is List && f.length == 4) [for (final v in f) (v as num).toDouble()],
            ]
          : null,
    );
  }
}

/// What went wrong when talking to the server.
/// - notReachable: no answer in time, or no connection (server off, wrong address).
/// - badPhoto:     the server says the photo is wrong (400).
/// - busy:         the server is still loading its AI models (503).
enum ServerProblemKind { notReachable, badPhoto, busy }

class ServerProblem implements Exception {
  const ServerProblem(this.kind, this.details);
  final ServerProblemKind kind;
  final String details;

  @override
  String toString() => 'ServerProblem($kind): $details';
}

/// The only file that talks to the AI server.
/// The address comes from config.dart, so it changes in one place.
class DescribeApi {
  DescribeApi._();

  static final http.Client _client = http.Client();

  /// Sends one photo and returns the description.
  /// Throws [ServerProblem] if anything goes wrong.
  static Future<DescribeResult> describe({
    required Uint8List photo,
    required String language, // "en", "ar" or "fr"
    required String sessionId,
    required String trigger, // "auto" or "tap"
  }) async {
    final request = http.MultipartRequest('POST', Uri.parse('${AppConfig.serverUrl}/describe'))
      ..fields['language'] = language
      ..fields['session_id'] = sessionId
      ..fields['trigger'] = trigger
      ..files.add(http.MultipartFile.fromBytes('image', photo, filename: 'photo.jpg'))
      // A new connection for every photo: the server closes idle connections after
      // 5 seconds, and reusing a closed one fails at once ("not reachable").
      ..persistentConnection = false;

    final http.Response response;
    try {
      // The whole trip (send + receive) must finish within AppConfig.describeTimeout.
      response = await () async {
        final streamed = await _client.send(request);
        return http.Response.fromStream(streamed);
      }()
          .timeout(AppConfig.describeTimeout);
    } on TimeoutException {
      throw ServerProblem(
        ServerProblemKind.notReachable,
        'No answer in ${AppConfig.describeTimeout.inSeconds} seconds',
      );
    } catch (e) {
      // SocketException, ClientException...: the server cannot be reached.
      throw ServerProblem(ServerProblemKind.notReachable, e.toString());
    }

    final body = utf8.decode(response.bodyBytes); // utf8: Arabic and French letters stay correct
    switch (response.statusCode) {
      case 200:
        return DescribeResult.fromJson(jsonDecode(body) as Map<String, dynamic>);
      case 400:
        throw ServerProblem(ServerProblemKind.badPhoto, body);
      case 503:
        throw ServerProblem(ServerProblemKind.busy, body);
      default:
        throw ServerProblem(ServerProblemKind.notReachable, 'HTTP ${response.statusCode}: $body');
    }
  }
}
