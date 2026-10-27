import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../services/auth_service.dart';
import '../theme/app_colors.dart';
import 'sign_in_screen.dart';
import 'start_gate.dart';

/// The start router: decides the first screen every time the app opens.
///
///   not signed in -> Sign in
///   signed in     -> camera door (StartGate: permission check, then the camera)
///
/// Step 6 adds Tips and Options here, only the first time.
/// It listens to Firebase, so signing in or out switches the screen by itself.
class AppStart extends StatelessWidget {
  const AppStart({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: AuthService.changes,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator(color: AppColors.teal)),
          );
        }
        if (snapshot.data == null) return const SignInScreen();
        return const StartGate();
      },
    );
  }
}
