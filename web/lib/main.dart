import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import 'firebase_options.dart';
import 'screens/account_gate.dart';
import 'screens/login_page.dart';
import 'services/web_auth.dart';
import 'theme/app_colors.dart';
import 'theme/app_theme.dart';

/// The web dashboard (step 6.4). Same Firebase project and accounts as the phone app.
/// It reads what the phone saved (profile, settings, sessions) and lets the user
/// change the phone's settings.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  debugPrint('Vision Assistant web: Firebase connected to ${Firebase.app().options.projectId}');
  runApp(const DashboardApp());
}

class DashboardApp extends StatelessWidget {
  const DashboardApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Vision Assistant Dashboard',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      home: StreamBuilder<User?>(
        stream: WebAuth.changes,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Scaffold(body: Center(child: CircularProgressIndicator(color: AppColors.teal)));
          }
          final user = snapshot.data;
          if (user == null) return const LoginPage();
          // A new key per account: signing in with another account starts fresh.
          // The gate shows invites and lets family choose whose account to view (step 6.5b).
          return AccountGate(key: ValueKey(user.uid));
        },
      ),
    );
  }
}
