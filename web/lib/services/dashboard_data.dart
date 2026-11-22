import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';

/// One camera session saved by the phone: users/{uid}/sessions/{id}
/// (fields in docs/firebase-structure.md, written by the app's SessionStore).
class SessionInfo {
  const SessionInfo({
    required this.id,
    required this.startedAt,
    required this.endedAt,
    required this.lastAt,
    required this.live,
    required this.language,
    required this.device,
    required this.lastText,
    required this.descriptions,
    required this.questions,
    required this.alerts,
    this.hasFrames = false,
  });

  final String id; // "2026-11-07_20-56-10"
  final DateTime? startedAt;
  final DateTime? endedAt;
  final DateTime? lastAt; // the phone updates it at least every 30 s while live
  final bool live;
  final String language; // "en", "ar", "fr"
  final String device; // "android", "iOS"
  final String? lastText;
  final int descriptions;
  final int questions;
  final int alerts;

  /// The phone recorded a session video ("Record session video", step 6.13b).
  final bool hasFrames;

  /// Live = the phone says so AND it gave a sign of life in the last 60 s.
  /// (If the app was killed without closing the session, lastAt gets old.)
  bool get isLiveNow {
    final last = lastAt;
    return live && last != null && DateTime.now().difference(last) < const Duration(seconds: 60);
  }

  /// How long it lasted (or has lasted until now / the last sign of life).
  Duration get length {
    final start = startedAt;
    if (start == null) return Duration.zero;
    final end = endedAt ?? (isLiveNow ? DateTime.now() : lastAt) ?? start;
    final d = end.difference(start);
    return d.isNegative ? Duration.zero : d;
  }

  factory SessionInfo.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data() ?? const {};
    final counts = (data['counts'] as Map<String, dynamic>?) ?? const {};
    return SessionInfo(
      id: doc.id,
      startedAt: _time(data['startedAt']) ?? _timeFromId(doc.id),
      endedAt: _time(data['endedAt']),
      lastAt: _time(data['lastAt']),
      live: data['live'] as bool? ?? false,
      language: data['language'] as String? ?? 'en',
      device: data['device'] as String? ?? '',
      lastText: data['lastText'] as String?,
      descriptions: (counts['descriptions'] as num?)?.toInt() ?? 0,
      questions: (counts['questions'] as num?)?.toInt() ?? 0,
      alerts: (counts['alerts'] as num?)?.toInt() ?? 0,
      hasFrames: data['hasFrames'] as bool? ?? false,
    );
  }

  static DateTime? _time(Object? value) => value is Timestamp ? value.toDate() : null;

  /// A just-created session may not have its server time yet:
  /// the id "2026-11-07_20-56-10" already says when it started.
  static DateTime? _timeFromId(String id) {
    final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})_(\d{2})-(\d{2})-(\d{2})$').firstMatch(id);
    if (m == null) return null;
    final n = [for (var i = 1; i <= 6; i++) int.parse(m.group(i)!)];
    return DateTime(n[0], n[1], n[2], n[3], n[4], n[5]);
  }
}

/// What the phone sent for live watching (step 6.5d): sessions/{id}/live/now.
/// Only exists while someone is watching. Replaced after each description.
class LiveFrame {
  const LiveFrame({required this.image, required this.width, required this.height, required this.at,
      required this.text, required this.alertLevel, required this.alertText, required this.objects});

  final Uint8List? image; // small JPEG, 480 px
  final int width; // picture size in pixels (0 = unknown)
  final int height;
  final DateTime? at;
  final String? text; // null = the AI has not answered for this picture yet
  final String? alertLevel; // "stop" | "careful" | null
  final String? alertText;
  final List<Map<String, dynamic>> objects; // name, position, distance_m, box [l, t, r, b], hazard

  static LiveFrame? fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data();
    if (d == null) return null;
    final alert = d['alert'] as Map<String, dynamic>?;
    final at = d['at'];
    return LiveFrame(
      image: (d['image'] as Blob?)?.bytes,
      width: (d['width'] as num?)?.toInt() ?? 0,
      height: (d['height'] as num?)?.toInt() ?? 0,
      at: at is Timestamp ? at.toDate() : null,
      text: d['text'] as String?,
      alertLevel: alert?['level'] as String?,
      alertText: alert?['text'] as String?,
      objects: [for (final o in (d['objects'] as List? ?? const [])) Map<String, dynamic>.from(o as Map)],
    );
  }
}

/// One line of a session's history (step 6.8, written by the phone):
/// users/{uid}/sessions/{id}/events/{eventId}
class SessionEvent {
  const SessionEvent({
    required this.id,
    required this.type,
    required this.time,
    required this.text,
    required this.question,
    required this.alertLevel,
    required this.objects,
    required this.serverMs,
    this.image,
    this.width = 0,
    this.height = 0,
  });

  final String id;
  final String type; // "description" | "question" | "alert"
  final DateTime? time;
  final String text; // what the user was told
  final String? question; // questions only: what Whisper heard
  final String? alertLevel; // alerts only: "stop" | "careful"
  final List<Map<String, dynamic>> objects; // name, position, distance_m, hazard
  final int? serverMs; // how long the AI took

  /// The small picture, only if "Keep pictures for replay" was on (step 6.13).
  final Uint8List? image;
  final int width;
  final int height;

  bool get isAlert => type == 'alert';
  bool get isQuestion => type == 'question';
  bool get isDescription => type == 'description';

  factory SessionEvent.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const {};
    final phone = d['phoneTime'];
    final server = d['time'];
    return SessionEvent(
      id: doc.id,
      type: d['type'] as String? ?? 'description',
      // The phone's time is always there (the server time arrives a moment later).
      time: phone is Timestamp ? phone.toDate() : (server is Timestamp ? server.toDate() : null),
      text: d['text'] as String? ?? '',
      question: d['question'] as String?,
      alertLevel: d['alertLevel'] as String?,
      objects: [for (final o in (d['objects'] as List? ?? const [])) Map<String, dynamic>.from(o as Map)],
      serverMs: (d['serverMs'] as num?)?.toInt(),
      image: d['image'] is Blob ? (d['image'] as Blob).bytes : null,
      width: (d['width'] as num?)?.toInt() ?? 0,
      height: (d['height'] as num?)?.toInt() ?? 0,
    );
  }
}

/// One picture of a session video (step 6.13b): users/{uid}/sessions/{id}/frames/{frameId}
class VideoFrame {
  const VideoFrame({
    required this.time,
    required this.image,
    required this.width,
    required this.height,
    required this.text,
    required this.alertLevel,
    required this.objects,
  });

  final DateTime time;
  final Uint8List image;
  final int width;
  final int height;
  final String text; // what the app said for this photo
  final String? alertLevel; // "stop" | "careful" | null
  final List<Map<String, dynamic>> objects; // with box [l, t, r, b]

  static VideoFrame? fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const {};
    final image = d['image'];
    final phone = d['phoneTime'];
    if (image is! Blob || phone is! Timestamp) return null;
    return VideoFrame(
      time: phone.toDate(),
      image: image.bytes,
      width: (d['width'] as num?)?.toInt() ?? 0,
      height: (d['height'] as num?)?.toInt() ?? 0,
      text: d['text'] as String? ?? '',
      alertLevel: d['alertLevel'] as String?,
      objects: [for (final o in (d['objects'] as List? ?? const [])) Map<String, dynamic>.from(o as Map)],
    );
  }
}

/// The date ranges of the Overview page.
enum DateRange {
  week('Last 7 days', 7),
  month('Last 30 days', 30),
  all('All time', 0);

  const DateRange(this.label, this.days);
  final String label;
  final int days; // 0 = no limit

  bool contains(SessionInfo s) {
    if (days == 0) return true;
    final start = s.startedAt;
    return start != null && DateTime.now().difference(start) < Duration(days: days);
  }
}

/// Totals for the Overview cards.
class Totals {
  const Totals(this.sessions, this.descriptions, this.questions, this.alerts);
  final int sessions;
  final int descriptions;
  final int questions;
  final int alerts;

  factory Totals.of(Iterable<SessionInfo> sessions) {
    var d = 0, q = 0, a = 0, n = 0;
    for (final s in sessions) {
      n++;
      d += s.descriptions;
      q += s.questions;
      a += s.alerts;
    }
    return Totals(n, d, q, a);
  }
}

/// Everything the dashboard reads from Firestore. Live: the page updates
/// by itself when the phone writes something new.
class DashboardData {
  DashboardData._();

  static final FirebaseFirestore _db = FirebaseFirestore.instance;

  static DocumentReference<Map<String, dynamic>> profile(String uid) => _db.collection('users').doc(uid);

  /// The user's profile (email, name, settings...).
  static Stream<Map<String, dynamic>?> profileOf(String uid) =>
      profile(uid).snapshots().map((doc) => doc.data());

  /// Live watching (step 6.5c): "I am watching this session".
  /// `since` changes every time, so the phone can announce it again.
  static Future<void> startWatching({required String ownerUid, required String sessionId, required String myUid, required String myName}) =>
      profile(ownerUid).collection('sessions').doc(sessionId).collection('watchers').doc(myUid).set({
        'name': myName,
        'since': FieldValue.serverTimestamp(),
      });

  static Future<void> stopWatching({required String ownerUid, required String sessionId, required String myUid}) =>
      profile(ownerUid).collection('sessions').doc(sessionId).collection('watchers').doc(myUid).delete();

  /// The live picture + sentence + alert of a session (step 6.5d).
  static Stream<LiveFrame?> liveFrameOf(String ownerUid, String sessionId) => profile(ownerUid)
      .collection('sessions')
      .doc(sessionId)
      .collection('live')
      .doc('now')
      .snapshots()
      .map(LiveFrame.fromDoc);

  /// One session, live (the details window keeps its numbers up to date).
  static Stream<SessionInfo> sessionOf(String uid, String sessionId) =>
      profile(uid).collection('sessions').doc(sessionId).snapshots().map(SessionInfo.fromDoc);

  static CollectionReference<Map<String, dynamic>> _events(String uid, String sessionId) =>
      profile(uid).collection('sessions').doc(sessionId).collection('events');

  /// The history of one session, in order (step 6.9). Live: a session that is
  /// still running adds lines by itself.
  static Stream<List<SessionEvent>> eventsOf(String uid, String sessionId) => _events(uid, sessionId)
      .orderBy('phoneTime')
      .limit(2000)
      .snapshots()
      .map((q) => [for (final doc in q.docs) SessionEvent.fromDoc(doc)]);

  /// All the pictures of a session video, in order (step 6.13b).
  static Future<List<VideoFrame>> framesOf(String uid, String sessionId) async {
    final q = await profile(uid)
        .collection('sessions')
        .doc(sessionId)
        .collection('frames')
        .orderBy('phoneTime')
        .limit(3000)
        .get();
    return q.docs.map(VideoFrame.fromDoc).whereType<VideoFrame>().toList();
  }

  /// The events of several sessions at once, for the Stats page (step 6.9).
  static Future<List<SessionEvent>> eventsOfSessions(String uid, List<String> sessionIds) async {
    final lists = await Future.wait([
      for (final id in sessionIds)
        _events(uid, id).limit(2000).get().then((q) => [for (final doc in q.docs) SessionEvent.fromDoc(doc)]),
    ]);
    return [for (final list in lists) ...list];
  }

  /// All sessions, newest first (the 500 most recent are more than enough here).
  static Stream<List<SessionInfo>> sessionsOf(String uid) => profile(uid)
      .collection('sessions')
      .orderBy('startedAt', descending: true)
      .limit(500)
      .snapshots()
      .map((q) => [for (final doc in q.docs) SessionInfo.fromDoc(doc)]);
}
