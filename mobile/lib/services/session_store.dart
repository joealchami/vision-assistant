import 'dart:async';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../app_settings.dart';
import 'auth_service.dart';
import 'describe_api.dart';
import 'privacy_blur.dart';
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
/// No recording is ever saved. No photo either, UNLESS the user turns on
/// "Keep pictures for replay" (step 6.13): then each event also keeps one small
/// picture (480 px, about 30 KB) for the web replay, deleted after 7 days.
///
/// Writes never block the camera: Firestore keeps them on the phone
/// and sends them as soon as there is internet.
class SessionStore {
  SessionStore._();

  static DocumentReference<Map<String, dynamic>>? _current;
  static Timer? _heartbeat;
  static bool _markedHasImages = false; // the session says "has pictures" once
  static bool _markedHasFrames = false; // the session says "has a video" once
  static bool _savingFrame = false; // never two video frames at once (slow internet)

  /// Replay pictures are kept this long (step 6.13).
  static const keepPicturesFor = Duration(days: 7);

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
    _markedHasImages = false;
    _markedHasFrames = false;
    unawaited(_deleteOldPictures(profile)); // privacy: nothing older than 7 days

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
  static void countDescription(
    String text, {
    List<Map<String, dynamic>> objects = const [],
    int? serverMs,
    Uint8List? photo, // kept only if "Keep pictures for replay" is on
    List<List<double>>? faces, // from the server, blurred before saving (step 6.15)
  }) {
    _update({
      'counts.descriptions': FieldValue.increment(1),
      'lastText': text,
      'lastAt': FieldValue.serverTimestamp(),
    });
    _addEvent({'type': 'description', 'text': text, 'objects': _small(objects), 'serverMs': serverMs},
        photo: photo, faces: faces);
  }

  /// A spoken question and its answer (step 6.6).
  static void countQuestion(String question, String answer, {int? serverMs, Uint8List? photo}) {
    _update({
      'counts.questions': FieldValue.increment(1),
      'lastQuestion': question,
      'lastText': answer,
      'lastAt': FieldValue.serverTimestamp(),
    });
    _addEvent({'type': 'question', 'question': question, 'text': answer, 'serverMs': serverMs}, photo: photo);
  }

  /// A new alert (Stop or Careful).
  static void countAlert(
    String text, {
    required String level, // "stop" or "careful"
    List<Map<String, dynamic>> objects = const [],
    int? serverMs,
    Uint8List? photo,
    List<List<double>>? faces,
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
    }, photo: photo, faces: faces);
  }

  /// One line of the session's history, read by the web timeline and Stats (step 6.8).
  /// The id is the time, so events sort by themselves: "14-20-07-123".
  /// [faces]: where the server found faces. A question's answer has none, so a
  /// question never keeps a picture (its faces were not checked, step 6.15).
  static void _addEvent(Map<String, Object?> data, {Uint8List? photo, List<List<double>>? faces}) {
    final session = _current;
    if (session == null) return;
    final now = DateTime.now();
    String two(int n) => n.toString().padLeft(2, '0');
    final id = '${two(now.hour)}-${two(now.minute)}-${two(now.second)}-${now.millisecond.toString().padLeft(3, '0')}';
    final keepPicture = AppSettings.keepPictures && photo != null;
    _write(() async {
      final picture = <String, Object?>{};
      final blurred = keepPicture
          ? await PrivacyBlur.thumbnail(photo!, faces: faces, objects: _objectsOf(data)) // faces blurred (step 6.15)
          : null;
      if (blurred != null) {
        final (jpeg, width, height) = blurred;
        picture.addAll({'image': Blob(jpeg), 'width': width, 'height': height, 'hasImage': true});
        if (!_markedHasImages) {
          _markedHasImages = true;
          await session.update({'hasImages': true}); // found by the 7-day clean-up
        }
      }
      await session.collection('events').doc(id).set({
        ...data,
        ...picture,
        'time': FieldValue.serverTimestamp(),
        'phoneTime': Timestamp.fromDate(now), // exact order even before the server time arrives
      });
    });
  }

  /// One frame of the session video (step 6.13b), after EVERY photo, only if
  /// "Record session video" is on:
  ///   users/{uid}/sessions/{id}/frames/{frameId}
  ///     image, width, height, time, phoneTime, text, alertLevel, alertText, objects (with boxes)
  static void addFrame(Uint8List photo, DescribeResult result) {
    final session = _current;
    if (session == null || !AppSettings.recordVideo || _savingFrame) return;
    _savingFrame = true;
    final now = DateTime.now();
    String two(int n) => n.toString().padLeft(2, '0');
    final id = '${two(now.hour)}-${two(now.minute)}-${two(now.second)}-${now.millisecond.toString().padLeft(3, '0')}';
    _write(() async {
      try {
        // Faces blurred on the phone first (step 6.15); no frame if they could not be checked.
        final blurred = await PrivacyBlur.thumbnail(photo, faces: result.faces, objects: result.rawObjects);
        if (blurred == null) return;
        final (jpeg, width, height) = blurred;
        if (!_markedHasFrames) {
          _markedHasFrames = true;
          await session.update({'hasFrames': true}); // the web shows the Video button
        }
        await session.collection('frames').doc(id).set({
          'image': Blob(jpeg),
          'width': width,
          'height': height,
          'time': FieldValue.serverTimestamp(),
          'phoneTime': Timestamp.fromDate(now),
          'text': result.text,
          'alertLevel': result.alertLevel?.name,
          'alertText': result.alertText,
          'photoProblem': result.photoProblem != null,
          'objects': _small(result.rawObjects),
        });
      } finally {
        _savingFrame = false;
      }
    });
  }

  /// Removes the pictures (not the words) of sessions older than 7 days.
  /// Runs when a session starts. Only sessions marked hasImages are read.
  static Future<void> _deleteOldPictures(DocumentReference<Map<String, dynamic>> profile) async {
    try {
      final cutoff = DateTime.now().subtract(keepPicturesFor);
      final sessions = await profile.collection('sessions').where('hasImages', isEqualTo: true).get();
      for (final s in sessions.docs) {
        final started = (s.data()['startedAt'] as Timestamp?)?.toDate();
        if (started == null || started.isAfter(cutoff)) continue;
        final events = await s.reference.collection('events').where('hasImage', isEqualTo: true).get();
        final docs = events.docs;
        for (var i = 0; i < docs.length; i += 400) {
          final batch = FirebaseFirestore.instance.batch();
          for (final e in docs.skip(i).take(400)) {
            batch.update(e.reference, {
              'image': FieldValue.delete(),
              'width': FieldValue.delete(),
              'height': FieldValue.delete(),
              'hasImage': false,
            });
          }
          await batch.commit();
        }
        await s.reference.update({'hasImages': false});
        debugPrint('Vision Assistant: old replay pictures deleted (${s.id}, ${docs.length})');
      }

      // The session videos (step 6.13b): older than 7 days = deleted completely.
      final withVideo = await profile.collection('sessions').where('hasFrames', isEqualTo: true).get();
      for (final s in withVideo.docs) {
        final started = (s.data()['startedAt'] as Timestamp?)?.toDate();
        if (started == null || started.isAfter(cutoff)) continue;
        final frames = (await s.reference.collection('frames').get()).docs;
        for (var i = 0; i < frames.length; i += 400) {
          final batch = FirebaseFirestore.instance.batch();
          for (final f in frames.skip(i).take(400)) {
            batch.delete(f.reference);
          }
          await batch.commit();
        }
        await s.reference.update({'hasFrames': false});
        debugPrint('Vision Assistant: old session video deleted (${s.id}, ${frames.length} frames)');
      }
    } catch (e) {
      debugPrint('Vision Assistant: old pictures not deleted ($e)');
    }
  }

  /// The objects of an event (with their boxes), for blurring the heads of people.
  static List<Map<String, dynamic>> _objectsOf(Map<String, Object?> data) => [
        for (final o in (data['objects'] as List? ?? const [])) Map<String, dynamic>.from(o as Map),
      ];

  /// Only what the history needs, at most 10 objects. The box (4 numbers) is
  /// kept so the web replay can draw it on the picture (step 6.13).
  static List<Map<String, Object?>> _small(List<Map<String, dynamic>> objects) => [
        for (final o in objects.take(10))
          {
            'name': o['name'],
            'position': o['position'],
            'distance_m': o['distance_m'],
            'hazard': o['hazard'] ?? false,
            if (o['box'] is List) 'box': o['box'],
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
