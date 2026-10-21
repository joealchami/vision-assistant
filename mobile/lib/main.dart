import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'screens/start_gate.dart';
import 'theme/app_theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();

  // Portrait only: "left" and "right" in the descriptions must stay correct.
  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);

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
      // Later (step 5): Sign in -> Tips -> Options come before the StartGate.
      home: const StartGate(),
    );
  }
}
