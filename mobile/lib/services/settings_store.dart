import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../app_settings.dart';
import 'auth_service.dart';
import 'user_store.dart';

/// Loads and saves AppSettings in the user's profile: users/{uid}.settings
class SettingsStore {
  SettingsStore._();

  /// True once this user's settings were read (from the internet or from the
  /// copy Firestore keeps on the phone). While false, [save] does nothing, so a
  /// slow connection can never replace the user's real settings with the defaults.
  static bool loaded = false;

  /// Called when the app opens (signed in). Never throws.
  /// 1. Ask Firestore on the internet (8 seconds maximum).
  /// 2. Too slow or offline: use the copy Firestore keeps on the phone.
  /// 3. No copy either: keep the defaults, and do not save over the real settings.
  static Future<void> load() async {
    loaded = false;
    final user = AuthService.currentUser;
    if (user == null) return;
    final doc = UserStore.doc(user.uid);
    try {
      final snapshot = await doc.get().timeout(const Duration(seconds: 8));
      AppSettings.fromMap(snapshot.data()?['settings'] as Map<String, dynamic>?);
      loaded = true;
      debugPrint('Vision Assistant: settings loaded (setupDone: ${AppSettings.setupDone})');
      return;
    } catch (e) {
      debugPrint('Vision Assistant: settings not loaded from the internet ($e), trying the phone copy');
    }
    try {
      final snapshot = await doc.get(const GetOptions(source: Source.cache));
      AppSettings.fromMap(snapshot.data()?['settings'] as Map<String, dynamic>?);
      loaded = true;
      debugPrint('Vision Assistant: settings loaded from the phone copy (setupDone: ${AppSettings.setupDone})');
    } catch (e) {
      debugPrint('Vision Assistant: no phone copy either, using defaults without saving ($e)');
    }
  }

  /// Saves all settings. Runs in the background: never blocks the screen.
  static void save() {
    final user = AuthService.currentUser;
    if (user == null) return;
    if (!loaded) {
      debugPrint('Vision Assistant: settings not saved (never loaded, the real ones are kept)');
      return;
    }
    unawaited(UserStore.doc(user.uid)
        .set({'settings': AppSettings.toMap()}, SetOptions(merge: true))
        .catchError((Object e) => debugPrint('Vision Assistant: settings not saved ($e)')));
  }
}
