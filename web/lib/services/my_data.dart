import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'dashboard_data.dart';

/// "Your data" (step 6.11, privacy): download everything, delete the history,
/// or delete the whole account. Only the owner can do this (Settings page).
///
/// What exists to download or delete (docs/firebase-structure.md):
///   users/{uid}                          profile + settings
///   users/{uid}/sessions/{id}            each time the camera opened
///   users/{uid}/sessions/{id}/events     what was said (no photo, no recording)
///   .../watchers, .../live/now           temporary, live watching only
///   invites/{uid}_*, access/{uid}_*      family access given by this user
///   access/*_{uid}                       family access this user has to others
class MyData {
  MyData._();

  static final FirebaseFirestore _db = FirebaseFirestore.instance;

  // ------------------------------------------------------------ download

  /// Everything about the user, as nicely indented JSON text.
  static Future<String> exportJson(String uid) async {
    final profileDoc = await DashboardData.profile(uid).get();
    final sessions = await DashboardData.profile(uid).collection('sessions').orderBy('startedAt').get();

    final sessionList = <Map<String, Object?>>[];
    for (final s in sessions.docs) {
      final events = await s.reference.collection('events').orderBy('phoneTime').get();
      sessionList.add({
        'id': s.id,
        ..._clean(s.data()),
        'events': [
          for (final e in events.docs) {'id': e.id, ..._clean(e.data())},
        ],
      });
    }

    final export = {
      'app': 'Vision Assistant',
      'exportedAt': DateTime.now().toIso8601String(),
      'note': 'No photo and no voice recording is ever stored. Only the words that were said and the names of objects.',
      'profile': _clean(profileDoc.data() ?? const {}),
      'sessions': sessionList,
    };
    return const JsonEncoder.withIndent('  ').convert(export);
  }

  /// Firestore values -> JSON values (times become "2026-11-21T10:24:18.000").
  static Map<String, Object?> _clean(Map<String, dynamic> data) =>
      {for (final e in data.entries) e.key: _value(e.value)};

  static Object? _value(Object? v) {
    if (v is Timestamp) return v.toDate().toIso8601String();
    if (v is Map) return {for (final e in v.entries) '${e.key}': _value(e.value)};
    if (v is List) return [for (final x in v) _value(x)];
    if (v is Blob || v is Uint8List) return null; // pictures are never exported (none are kept anyway)
    if (v is num || v is String || v is bool || v == null) return v;
    return v.toString();
  }

  // ------------------------------------------------------------ delete

  /// Deletes every session with its events (and any live-watching leftovers).
  /// The profile, settings and family access stay. Returns how many sessions.
  static Future<int> deleteHistory(String uid, {void Function(int done, int total)? progress}) async {
    final sessions = await DashboardData.profile(uid).collection('sessions').get();
    var done = 0;
    for (final s in sessions.docs) {
      for (final sub in const ['events', 'frames', 'watchers', 'live']) {
        await _deleteAll(await s.reference.collection(sub).get());
      }
      await s.reference.delete();
      done++;
      progress?.call(done, sessions.docs.length);
    }
    return done;
  }

  /// Deletes every saved picture (replay pictures and session videos) but keeps
  /// the history: the words, objects and times stay (step 6.15). Returns how many pictures.
  static Future<int> deletePictures(String uid) async {
    final sessions = await DashboardData.profile(uid).collection('sessions').get();
    var removed = 0;
    for (final s in sessions.docs) {
      final frames = await s.reference.collection('frames').get();
      await _deleteAll(frames);
      removed += frames.docs.length;

      final withImage = (await s.reference.collection('events').get())
          .docs
          .where((e) => e.data().containsKey('image'))
          .toList();
      for (var i = 0; i < withImage.length; i += 400) {
        final batch = _db.batch();
        for (final e in withImage.skip(i).take(400)) {
          batch.update(e.reference, {
            'image': FieldValue.delete(),
            'width': FieldValue.delete(),
            'height': FieldValue.delete(),
            'hasImage': false,
          });
        }
        await batch.commit();
      }
      removed += withImage.length;
      if (frames.docs.isNotEmpty || withImage.isNotEmpty) {
        await s.reference.update({'hasImages': false, 'hasFrames': false});
      }
    }
    return removed;
  }

  /// Deletes in groups of 400 (Firestore allows at most 500 changes per batch).
  static Future<void> _deleteAll(QuerySnapshot<Map<String, dynamic>> query) async {
    final docs = query.docs;
    for (var i = 0; i < docs.length; i += 400) {
      final batch = _db.batch();
      for (final d in docs.skip(i).take(400)) {
        batch.delete(d.reference);
      }
      await batch.commit();
    }
  }

  /// Firebase only lets an account be deleted a few minutes after signing in.
  static bool get signedInRecently {
    final last = FirebaseAuth.instance.currentUser?.metadata.lastSignInTime;
    return last != null && DateTime.now().difference(last) < const Duration(minutes: 4);
  }

  /// Deletes EVERYTHING, then the account itself. Returns null when it worked,
  /// or a message to show.
  static Future<String?> deleteAccount({void Function(String step)? progress}) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return 'Sign in first.';
    if (!signedInRecently) {
      return 'For your safety, sign out and sign in again, then delete the account within 4 minutes.';
    }
    final uid = user.uid;
    try {
      progress?.call('Deleting the history…');
      await deleteHistory(uid);

      progress?.call('Removing family access…');
      await _deleteAll(await _db.collection('invites').where('ownerUid', isEqualTo: uid).get());
      await _deleteAll(await _db.collection('access').where('ownerUid', isEqualTo: uid).get());
      await _deleteAll(await _db.collection('access').where('memberUid', isEqualTo: uid).get());

      progress?.call('Deleting the profile and settings…');
      await DashboardData.profile(uid).delete();

      progress?.call('Deleting the account…');
      await user.delete(); // signs out by itself: the page goes back to Sign in
      return null;
    } on FirebaseAuthException catch (e) {
      if (e.code == 'requires-recent-login') {
        return 'Your data is deleted. To delete the account too, sign out, sign in again and press it once more.';
      }
      return 'Not finished (${e.code}). Try again.';
    } catch (e) {
      return 'Not finished: $e';
    }
  }
}
