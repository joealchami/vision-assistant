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

  /// All sessions, newest first (the 500 most recent are more than enough here).
  static Stream<List<SessionInfo>> sessionsOf(String uid) => profile(uid)
      .collection('sessions')
      .orderBy('startedAt', descending: true)
      .limit(500)
      .snapshots()
      .map((q) => [for (final doc in q.docs) SessionInfo.fromDoc(doc)]);
}
