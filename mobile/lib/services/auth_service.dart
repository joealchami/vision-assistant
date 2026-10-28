import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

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
  static Future<String?> createAccount(String email, String password) =>
      _run(() => _auth.createUserWithEmailAndPassword(email: email.trim(), password: password));

  static bool _googleReady = false;

  /// "Continue with Google", the way Firebase recommends on Android and iPhone:
  /// 1. the google_sign_in package shows the phone's own Google account picker,
  /// 2. it gives back a Google "ID token",
  /// 3. Firebase signs in with that token.
  /// Needs: Google enabled in Firebase + this computer's SHA-1 + fresh google-services.json.
  static Future<String?> signInWithGoogle() async {
    try {
      if (!_googleReady) {
        // On Android the Firebase "web client id" is read from google-services.json.
        await GoogleSignIn.instance.initialize();
        _googleReady = true;
      }
      final account = await GoogleSignIn.instance.authenticate();
      final idToken = account.authentication.idToken;
      if (idToken == null) return PromptId.signinFail;
      return _run(() => _auth.signInWithCredential(GoogleAuthProvider.credential(idToken: idToken)));
    } on GoogleSignInException catch (e) {
      debugPrint('Vision Assistant: Google sign-in problem ${e.code} ${e.description ?? ''}');
      return e.code == GoogleSignInExceptionCode.canceled ? PromptId.googleCancelled : PromptId.signinFail;
    } catch (e) {
      debugPrint('Vision Assistant: Google sign-in problem $e');
      return PromptId.signinFail;
    }
  }

  /// Signs out of Firebase, and of Google too (so the account picker shows next time).
  static Future<void> signOut() async {
    if (_googleReady) {
      try {
        await GoogleSignIn.instance.signOut();
      } catch (_) {}
    }
    await _auth.signOut();
  }

  static Future<String?> _run(Future<UserCredential> Function() action) async {
    try {
      final result = await action();
      // First time this account signs in: create its profile in Firestore.
      final user = result.user;
      if (user != null && (result.additionalUserInfo?.isNewUser ?? false)) {
        unawaited(UserStore.createProfile(user));
      }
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
        'account-exists-with-different-credential' => PromptId.authUseEmail,
        _ => PromptId.signinFail, // no internet, and anything unexpected
      };
}
