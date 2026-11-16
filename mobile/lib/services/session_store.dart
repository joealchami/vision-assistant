import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../app_settings.dart';
import 'auth_service.dart';
import 'live_share.dart';
import 'user_store.dart';

/// Saves each camera session in Firestore:
///   users/{uid}/sessions/{sessionId}
///
/// The app writes: start, counts, the last sentence, the end, and one event
/// for each thing it told the user (step 6.8):
///   users/{uid}/sessions/{sessionId}/events/{eventId}
///     type "description" | "question" | "alert", time, text,
///     question (questions only), alertLevel (alerts only), objects, serverMs
/// No photo and no recording is ever saved: only the words and the object names.
///
/// Writes never block the camera: Firestore keeps them on the phone
/// and sends them as soon as there is internet.
class SessionStore {
  SessionStore._();

  static DocumentReference<Map<String, dynamic>>? _current;
  static Timer? _heartbeat;

  /// "Still live" signal every 30 s. If the app is killed without closing the
  /// session, the web sees lastAt getting old and stops showing it as live.
  static const _heartbeatEvery = Duration(seconds: 30);

  static void start(String sessionId) {
    final user = AuthService.currentUser;
    if (user == null) return; // not signed in: nothing to save
    end(); // close any session still open

    final profile = UserStore.doc(user.uid);
    final session = profile.collection('sessions').doc(sessionId);
    _current = session;

    // Make sure the profile exists (also for accounts made before step 5.5).
    _write(() => profile.set({
          'email': user.email,
          'lastSeenAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true)));

    _write(() => session.set({
          'startedAt': FieldValue.serverTimestamp(),
          'endedAt': null,
          'language': AppSettings.language.name,
          'device': defaultTargetPlatform.name, // "android" / "iOS"
          'live': true,
          'lastAt': FieldValue.serverTimestamp(),
          'lastText': null,
          'counts': {'descriptions': 0, 'questions': 0, 'alerts': 0},
        }));

    _heartbeat = Timer.periodic(_heartbeatEvery, (_) {
      _update({'lastAt': FieldValue.serverTimestamp()});
    });
    debugPrint('Vision Assistant: session $sessionId started');
  }

  /// A new description was spoken and shown.
  static void countDescription(String text, {List<Map<String, dynamic>> objects = const [], int? serverMs}) {
    _update({
      'counts.descriptions': FieldValue.increment(1),
      'lastText': text,
      'lastAt': FieldValue.serverTimestamp(),
    });
    _addEvent({'type': 'description', 'text': text, 'objects': _small(objects), 'serverMs': serverMs});
  }

  /// A spoken question and its answer (step 6.6).
  static void countQuestion(String question, String answer, {int? serverMs}) {
    _update({
      'counts.questions': FieldValue.increment(1),
      'lastQuestion': question,
      'lastText': answer,
      'lastAt': FieldValue.serverTimestamp(),
    });
    _addEvent({'type': 'question', 'question': question, 'text': answer, 'serverMs': serverMs});
  }

  /// A new alert (Stop or Careful).
  static void countAlert(
    String text, {
    required String level, // "stop" or "careful"
    List<Map<String, dynamic>> objects = const [],
    int? serverMs,
  }) {
    _update({
      'counts.alerts': FieldValue.increment(1),
      'lastText': text,
      'lastAt': FieldValue.serverTimestamp(),
    });
    _addEvent({
      'type': 'alert',
      'text': text,
      'alertLevel': level,
      'objects': _small(objects),
      'serverMs': serverMs,
    });
  }

  /// One line of the session's history, read by the web timeline and Stats (step 6.8).
  /// The id is the time, so events sort by themselves: "14-20-07-123".
  static void _addEvent(Map<String, Object?> data) {
    final session = _current;
    if (session == null) return;
    final now = DateTime.now();
    String two(int n) => n.toString().padLeft(2, '0');
    final id = '${two(now.hour)}-${two(now.minute)}-${two(now.second)}-${now.millisecond.toString().padLeft(3, '0')}';
    _write(() => session.collection('events').doc(id).set({
          ...data,
          'time': FieldValue.serverTimestamp(),
          'phoneTime': Timestamp.fromDate(now), // exact order even before the server time arrives
        }));
  }

  /// Only what the history needs: no boxes, at most 10 objects.
  static List<Map<String, Object?>> _small(List<Map<String, dynamic>> objects) => [
        for (final o in objects.take(10))
          {
            'name': o['name'],
            'position': o['position'],
            'distance_m': o['distance_m'],
            'hazard': o['hazard'] ?? false,
          },
      ];

  /// The camera closed or the app went to the background.
  static void end() {
    LiveShare.instance.stop(); // nobody can watch an ended session (step 6.5d)
    final session = _current;
    if (session == null) return;
    _heartbeat?.cancel();
    _heartbeat = null;
    _current = null;
    _write(() => session.update({
          'endedAt': FieldValue.serverTimestamp(),
          'live': false,
        }));
    debugPrint('Vision Assistant: session ${session.id} ended');
  }

  static void _update(Map<String, Object?> data) {
    final session = _current;
    if (session == null) return;
    _write(() => session.update(data));
  }

  /// Runs a write in the background and only logs problems, so a Firebase
  /// problem never stops the camera or the voice.
  static void _write(Future<void> Function() action) {
    unawaited(action().catchError((Object e) {
      debugPrint('Vision Assistant: Firestore problem $e');
    }));
  }
}
