import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../app_settings.dart';
import '../services/auth_service.dart';
import '../services/settings_store.dart';
import '../theme/app_colors.dart';
import '../voice/speaker.dart';
import 'options_screen.dart';
import 'sign_in_screen.dart';
import 'start_gate.dart';
import 'tips_screen.dart';

/// The start router: decides the first screen every time the app opens.
///
///   not signed in            -> Sign in
///   signed in, first time    -> Tips -> Choose options -> camera door
///   signed in, already setup -> camera door (StartGate: permission check, camera)
///
/// It listens to Firebase, so signing in or out switches the screen by itself.
class AppStart extends StatelessWidget {
  const AppStart({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: AuthService.changes,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) return const _Loading();
        final user = snapshot.data;
        if (user == null) return const SignInScreen();
        // A new key per user: a different account starts its own flow.
        return _SignedInFlow(key: ValueKey(user.uid));
      },
    );
  }
}

enum _Stage { loading, tips, options, camera }

class _SignedInFlow extends StatefulWidget {
  const _SignedInFlow({super.key});

  @override
  State<_SignedInFlow> createState() => _SignedInFlowState();
}

class _SignedInFlowState extends State<_SignedInFlow> {
  _Stage _stage = _Stage.loading;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    AppSettings.reset(); // start clean (another account may have used this phone)
    await SettingsStore.load(); // this user's language, speed, ... from Firestore
    await Speaker.instance.configure(language: AppSettings.language, speed: AppSettings.speechSpeed);
    if (!mounted) return;
    // Settings could not be read at all (no internet, no copy on the phone):
    // go to the camera with the defaults instead of showing the first-time
    // screens again to someone who already did them.
    final firstTime = SettingsStore.loaded && !AppSettings.setupDone;
    setState(() => _stage = firstTime ? _Stage.tips : _Stage.camera);
  }

  void _optionsDone() {
    AppSettings.setupDone = true;
    SettingsStore.save();
    setState(() => _stage = _Stage.camera);
  }

  @override
  Widget build(BuildContext context) {
    return switch (_stage) {
      _Stage.loading => const _Loading(),
      _Stage.tips => TipsScreen(onNext: () => setState(() => _stage = _Stage.options)),
      _Stage.options => OptionsScreen(onDone: _optionsDone),
      _Stage.camera => const StartGate(),
    };
  }
}

class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(body: Center(child: CircularProgressIndicator(color: AppColors.teal)));
  }
}
