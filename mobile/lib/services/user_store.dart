import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../app_settings.dart';

/// The user's profile in Firestore: users/{uid}
/// (structure in docs/firebase-structure.md).
class UserStore {
  UserStore._();

  static final FirebaseFirestore _db = FirebaseFirestore.instance;

  /// users/{uid}: the folder that holds everything of one user.
  static DocumentReference<Map<String, dynamic>> doc(String uid) => _db.collection('users').doc(uid);

  /// Called once for a new account (email "Create a new account", or the first Google sign-in).
  static Future<void> createProfile(User user) async {
    try {
      await doc(user.uid).set({
        'email': user.email,
        'name': user.displayName, // from Google; null for email accounts
        'createdAt': FieldValue.serverTimestamp(),
        'settings': AppSettings.toMap(),
        'family': <String>[], // emails allowed to watch (step 6)
      }, SetOptions(merge: true));
      debugPrint('Vision Assistant: profile created for ${user.email}');
    } catch (e) {
      debugPrint('Vision Assistant: profile problem $e');
    }
  }
}
