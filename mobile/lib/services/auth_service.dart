import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../voice/voice_prompts.dart';
import 'user_store.dart';

/// The only file that talks to Firebase Authentication.
///
/// Firebase remembers the signed-in user on the phone,
/// so the user signs in once and stays signed in.
class AuthService {
  AuthService._();

  static final FirebaseAuth _auth = FirebaseAuth.instance;

  /// Tells the app every time the user signs in or out.
  static Stream<User?> get changes => _auth.authStateChanges();

  static User? get currentUser => _auth.currentUser;

  /// Returns null when it worked, or the PromptId of the problem to speak and show.
  static Future<String?> signIn(String email, String password) =>
      _run(() => _auth.signInWithEmailAndPassword(email: email.trim(), password: password));

  /// Creates a new account (and signs in). Same return value as [signIn].
  /// Also creates the user's profile in Firestore (users/{uid}).
  static Future<String?> createAccount(String email, String password) async {
    final problem = await _run(() => _auth.createUserWithEmailAndPassword(email: email.trim(), password: password));
    final user = _auth.currentUser;
    if (problem == null && user != null) unawaited(UserStore.createProfile(user));
    return problem;
  }

  static Future<void> signOut() => _auth.signOut();

  static Future<String?> _run(Future<UserCredential> Function() action) async {
    try {
      await action();
      return null;
    } on FirebaseAuthException catch (e) {
      debugPrint('Vision Assistant: sign-in problem ${e.code}');
      return _promptFor(e.code);
    } catch (e) {
      debugPrint('Vision Assistant: sign-in problem $e');
      return PromptId.signinFail;
    }
  }

  /// Turns Firebase's error code into one of our spoken messages.
  static String _promptFor(String code) => switch (code) {
        'invalid-credential' ||
        'invalid-login-credentials' ||
        'wrong-password' ||
        'user-not-found' =>
          PromptId.authWrongPassword,
        'email-already-in-use' => PromptId.authEmailInUse,
        'weak-password' => PromptId.authWeakPassword,
        'invalid-email' => PromptId.authBadEmail,
        'too-many-requests' => PromptId.authTooMany,
        _ => PromptId.signinFail, // no internet, and anything unexpected
      };
}
