import 'package:firebase_auth/firebase_auth.dart';

/// Sign in for the web dashboard, with the SAME accounts as the mobile app
/// (Firebase Authentication: Email/Password and Google).
///
/// Every method returns null when it worked, or a short message to show.
class WebAuth {
  WebAuth._();

  static final FirebaseAuth _auth = FirebaseAuth.instance;

  /// Fires when someone signs in or out, so the page switches by itself.
  static Stream<User?> get changes => _auth.authStateChanges();

  static User? get currentUser => _auth.currentUser;

  static Future<String?> signIn(String email, String password) async {
    if (email.trim().isEmpty || password.isEmpty) return 'Type your email and password.';
    return _run(() => _auth.signInWithEmailAndPassword(email: email.trim(), password: password));
  }

  /// On the web, Google opens a small pop-up window (no extra package needed).
  static Future<String?> signInWithGoogle() {
    return _run(() => _auth.signInWithPopup(GoogleAuthProvider()));
  }

  static Future<String?> sendPasswordReset(String email) async {
    if (email.trim().isEmpty) return 'Type your email first, then tap "Forgot password?".';
    final problem = await _run(() => _auth.sendPasswordResetEmail(email: email.trim()));
    return problem ?? 'Email sent. Open the link in it to choose a new password.';
  }

  static Future<void> signOut() => _auth.signOut();

  static Future<String?> _run(Future<Object?> Function() action) async {
    try {
      await action();
      return null;
    } on FirebaseAuthException catch (e) {
      return _messageFor(e.code);
    } catch (_) {
      return 'Something went wrong. Check your internet and try again.';
    }
  }

  static String _messageFor(String code) {
    switch (code) {
      case 'invalid-credential':
      case 'wrong-password':
      case 'user-not-found':
        return 'Wrong email or password.';
      case 'invalid-email':
        return 'This email address is not valid.';
      case 'too-many-requests':
        return 'Too many tries. Wait a few minutes, then try again.';
      case 'popup-closed-by-user':
      case 'cancelled-popup-request':
        return 'Google sign-in was closed before it finished.';
      case 'popup-blocked':
        return 'The browser blocked the Google window. Allow pop-ups for this page and try again.';
      case 'account-exists-with-different-credential':
        return 'This email already signs in with a password. Use email and password.';
      case 'network-request-failed':
        return 'No internet connection.';
      default:
        return 'Could not sign in ($code).';
    }
  }
}
