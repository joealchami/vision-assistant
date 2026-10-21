import 'package:flutter/material.dart';

import '../app_settings.dart';
import '../theme/app_colors.dart';
import '../theme/app_icons.dart';
import '../theme/app_sizes.dart';
import '../theme/app_text.dart';
import '../voice/speaker.dart';
import '../voice/voice_prompts.dart';
import '../widgets/big_button.dart';

/// Design screen 4c. Only shown when "Ask before starting the camera"
/// is ON in Settings (it is OFF by default).
class StartConfirmScreen extends StatefulWidget {
  const StartConfirmScreen({super.key, required this.onStart});

  final VoidCallback onStart;

  @override
  State<StartConfirmScreen> createState() => _StartConfirmScreenState();
}

class _StartConfirmScreenState extends State<StartConfirmScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await Speaker.instance.configure(language: AppSettings.language, speed: AppSettings.speechSpeed);
      await Speaker.instance.say(
        VoicePrompts.get(PromptId.startCameraAsk, AppSettings.language),
        priority: SpeechPriority.answer,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.navy,
      body: Column(
        children: [
          Expanded(
            child: SafeArea(
              bottom: false,
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(AppSpace.s6),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 104,
                        height: 104,
                        decoration: BoxDecoration(
                          color: AppColors.teal,
                          borderRadius: BorderRadius.circular(AppRadius.xl),
                        ),
                        child: const Icon(AppIcons.camera, size: 52, color: AppColors.white),
                      ),
                      const SizedBox(height: AppSpace.s4),
                      Semantics(
                        header: true,
                        child: Text(
                          'Start the camera?',
                          textAlign: TextAlign.center,
                          style: AppText.mTitle.copyWith(color: AppColors.white, fontSize: 32),
                        ),
                      ),
                      const SizedBox(height: AppSpace.s2),
                      Text(
                        'You asked to confirm each time the app opens.',
                        textAlign: TextAlign.center,
                        style: AppText.mBody.copyWith(color: AppColors.hairline, fontSize: 18),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(AppSpace.s5, 28, AppSpace.s5, 36),
            decoration: const BoxDecoration(
              color: AppColors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.xl)),
            ),
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  BigButton(label: 'Start', variant: BigButtonVariant.hero, onPressed: widget.onStart),
                  const SizedBox(height: AppSpace.s3),
                  Text(
                    'Turn this question off in Settings: "Ask before starting the camera"',
                    textAlign: TextAlign.center,
                    style: AppText.mCaption.copyWith(color: AppColors.muted),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
