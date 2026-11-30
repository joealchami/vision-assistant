import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'firebase_options.dart';
import 'screens/app_start.dart';
import 'services/remote_log.dart';
import 'theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  RemoteLog.install(); // step 6.23: the app's messages also appear in the server's terminal

  // Portrait only: "left" and "right" in the descriptions must stay correct.
  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);

  // Connect to our Firebase project.
  // The settings come from firebase_options.dart (private: kept out of Git).
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  debugPrint(
    'Vision Assistant: Firebase connected to ${Firebase.app().options.projectId}',
  );

  runApp(const VisionAssistantApp());
}

class VisionAssistantApp extends StatelessWidget {
  const VisionAssistantApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Vision Assistant',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      // The start router: Sign in if needed, then the camera door.
      home: const AppStart(),
    );
  }
}
