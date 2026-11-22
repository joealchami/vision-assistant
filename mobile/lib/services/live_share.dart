import 'dart:async';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

import '../app_settings.dart';
import '../voice/speaker.dart';
import '../voice/voice_prompts.dart';
import 'auth_service.dart';
import 'describe_api.dart';
import 'user_store.dart';

/// Live watching from the web (step 6.5d).
///
/// 1. Watchers: the web writes sessions/{id}/watchers/{uid} when someone opens
///    the Live page. The phone listens, and says "<name> started watching live"
///    (family only, not the owner looking at their own phone).
/// 2. Live picture: ONLY while someone is watching, the phone writes ONE small
///    picture (480 px, about 30 KB) to sessions/{id}/live/now RIGHT AFTER taking
///    it (step 6.5e: the web does not wait for the AI), then adds the sentence,
///    the alert and the objects with their boxes when the server answers.
///    It is replaced every time and deleted when nobody watches or the session
///    ends: no photo is kept.
class LiveShare {
  LiveShare._();
  static final LiveShare instance = LiveShare._();

  DocumentReference<Map<String, dynamic>>? _session;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _watchersSub;
  final Map<String, DateTime?> _watchers = {}; // uid -> since
  bool _sending = false;
  Future<void>? _photoUpload; // the picture of this photo cycle, while it uploads
  bool _photoSent = false; // did this cycle's picture go out?

  bool get someoneWatching => _watchers.isNotEmpty;

  /// Called when the camera opens (a new session).
  void start(String sessionId, {required void Function(String name) onFamilyJoined}) {
    stop();
    final user = AuthService.currentUser;
    if (user == null) return;
    final session = UserStore.doc(user.uid).collection('sessions').doc(sessionId);
    _session = session;

    _watchersSub = session.collection('watchers').snapshots().listen((query) {
      for (final change in query.docChanges) {
        final uid = change.doc.id;
        if (change.type == DocumentChangeType.removed) {
          _watchers.remove(uid);
          continue;
        }
        final data = change.doc.data() ?? const <String, dynamic>{};
        final since = (data['since'] as Timestamp?)?.toDate();
        // New watcher, or the same person opened the Live page again (new "since").
        final isNew = !_watchers.containsKey(uid) || (since != null && since != _watchers[uid]);
        _watchers[uid] = since;
        if (isNew && uid != user.uid) {
          onFamilyJoined((data['name'] as String?) ?? 'Someone');
        }
      }
      debugPrint('Vision Assistant: ${_watchers.length} watching live');
      if (_watchers.isEmpty) _deleteFrame(session);
    }, onError: (Object e) => debugPrint('Vision Assistant: watchers problem $e'));
  }

  /// Step 1, right after the photo is taken: send the picture (only if someone
  /// watches). The old sentence, alert and boxes are cleared: they belonged to
  /// the previous picture.
  void sendPhoto(Uint8List photo) {
    _photoSent = false;
    final session = _session;
    if (session == null || !someoneWatching || _sending) return;
    _sending = true;
    _photoSent = true;
    _photoUpload = () async {
      try {
        final t = await compute(_thumbnail, photo); // off the main thread: the camera stays smooth
        await session.collection('live').doc('now').set({
          'image': Blob(t.$1),
          'width': t.$2,
          'height': t.$3,
          'at': FieldValue.serverTimestamp(),
          'text': null,
          'alert': null,
          'objects': [],
          'language': AppSettings.language.name,
        });
      } catch (e) {
        _photoSent = false;
        debugPrint('Vision Assistant: live picture not sent ($e)');
      } finally {
        _sending = false;
      }
    }();
  }

  /// Step 2, when the server answers: add the sentence, the alert and the
  /// objects (with their boxes) to the same picture.
  Future<void> sendResult(DescribeResult result) async {
    final session = _session;
    if (session == null || !_photoSent) return;
    await _photoUpload; // the picture must be there first
    if (!_photoSent) return;
    try {
      await session.collection('live').doc('now').update({
        'text': result.text,
        'alert': result.alertText == null
            ? null
            : {'level': result.alertLevel?.name, 'text': result.alertText},
        // As the server sent them: name, position, distance_m, box [l, t, r, b], hazard.
        'objects': result.rawObjects,
        'answeredAt': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      debugPrint('Vision Assistant: live answer not sent ($e)');
    }
  }

  /// Called when the session ends: stop listening and delete the live picture.
  void stop() {
    _watchersSub?.cancel();
    _watchersSub = null;
    _watchers.clear();
    final session = _session;
    _session = null;
    if (session != null) _deleteFrame(session);
  }

  void _deleteFrame(DocumentReference<Map<String, dynamic>> session) {
    unawaited(session.collection('live').doc('now').delete().catchError((Object e) {
      debugPrint('Vision Assistant: live picture not deleted ($e)');
    }));
  }

  /// 640 px photo -> 480 px, quality 65 (about 30 KB): small enough for a
  /// Firestore document, sharp enough to see. Returns (jpeg, width, height).
  /// Also used for the replay pictures (step 6.13).
  static (Uint8List, int, int) thumbnail(Uint8List jpeg) => _thumbnail(jpeg);

  static (Uint8List, int, int) _thumbnail(Uint8List jpeg) {
    final image = img.decodeJpg(jpeg);
    if (image == null) return (jpeg, 0, 0);
    final landscape = image.width >= image.height;
    final small = img.copyResize(image, width: landscape ? 480 : null, height: landscape ? null : 480);
    return (Uint8List.fromList(img.encodeJpg(small, quality: 65)), small.width, small.height);
  }

  /// "<name> started watching live." in the app's language.
  static String joinedSentence(String name, AppLanguage language) => switch (language) {
        AppLanguage.ar => '$name يشاهد الآن مباشرة.',
        AppLanguage.fr => '$name regarde en direct.',
        AppLanguage.en => '$name started watching live.',
      };
}
