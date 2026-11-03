import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../app_settings.dart';
import 'auth_service.dart';
import 'user_store.dart';

/// Loads and saves AppSettings in the user's profile: users/{uid}.settings
class SettingsStore {
  SettingsStore._();

  /// Called when the app opens (signed in). Never throws: if Firestore cannot be
  /// reached, the app keeps the defaults (or the copy Firestore keeps on the phone).
  static Future<void> load() async {
    final user = AuthService.currentUser;
    if (user == null) return;
    try {
      final snapshot = await UserStore.doc(user.uid).get().timeout(const Duration(seconds: 8));
      AppSettings.fromMap(snapshot.data()?['settings'] as Map<String, dynamic>?);
      debugPrint('Vision Assistant: settings loaded (setupDone: ${AppSettings.setupDone})');
    } catch (e) {
      debugPrint('Vision Assistant: settings not loaded, using defaults ($e)');
    }
  }

  /// Saves all settings. Runs in the background: never blocks the screen.
  static void save() {
    final user = AuthService.currentUser;
    if (user == null) return;
    unawaited(UserStore.doc(user.uid)
        .set({'settings': AppSettings.toMap()}, SetOptions(merge: true))
        .catchError((Object e) => debugPrint('Vision Assistant: settings not saved ($e)')));
  }
}
