import 'package:flutter/material.dart';

import '../app_settings.dart';
import '../theme/app_colors.dart';
import '../theme/app_icons.dart';
import '../theme/app_sizes.dart';
import '../theme/app_text.dart';
import '../voice/speaker.dart';
import '../voice/voice_prompts.dart';
import '../widgets/big_button.dart';

/// Design screen 2: Tips (first time only). The whole guide is read aloud.
class TipsScreen extends StatefulWidget {
  const TipsScreen({super.key, required this.onNext});

  final VoidCallback onNext;

  @override
  State<TipsScreen> createState() => _TipsScreenState();
}

class _TipsScreenState extends State<TipsScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Speaker.instance.say(VoicePrompts.get(PromptId.tipsOpen, AppSettings.language), priority: SpeechPriority.answer);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(AppSpace.s5, AppSpace.s6, AppSpace.s5, AppSpace.s6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: ListView(
                  children: [
                    Semantics(
                      header: true,
                      child: Text('Tips', style: AppText.mTitle.copyWith(color: AppColors.navy, fontSize: 32)),
                    ),
                    const SizedBox(height: AppSpace.s1),
                    Text(
                      'Five things to remember. This guide is read aloud.',
                      style: AppText.mBody.copyWith(color: AppColors.muted),
                    ),
                    const SizedBox(height: AppSpace.s4),
                    const _Tip(
                      icon: Icons.touch_app_outlined,
                      iconBackground: AppColors.navy,
                      title: 'Tap anywhere',
                      text: 'Hear what is in front of you',
                    ),
                    const _Tip(
                      icon: AppIcons.mic,
                      iconBackground: AppColors.teal,
                      title: 'Double-tap the screen',
                      text: 'Ask a question with your voice',
                    ),
                    const _Tip(
                      icon: Icons.screen_rotation_outlined,
                      iconBackground: AppColors.navy,
                      title: 'Shake the phone',
                      text: 'Repeat the last description',
                    ),
                    const _Tip(
                      icon: AppIcons.alert,
                      iconBackground: AppColors.red,
                      rowBackground: AppColors.redTint,
                      title: 'Alerts',
                      text: 'The phone vibrates and speaks if something is in your way',
                    ),
                    const _Tip(
                      icon: AppIcons.vibration,
                      iconBackground: AppColors.sun,
                      iconColor: AppColors.navy,
                      rowBackground: AppColors.sunTint,
                      title: 'Cannot hear?',
                      text: 'Hold two fingers on the screen for 3 seconds to switch to vibration mode',
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpace.s3),
              BigButton(label: 'Next', onPressed: widget.onNext),
              const SizedBox(height: AppSpace.s2),
              Text(
                'You can hear this guide again in Settings',
                textAlign: TextAlign.center,
                style: AppText.mCaption.copyWith(color: AppColors.muted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Tip extends StatelessWidget {
  const _Tip({
    required this.icon,
    required this.iconBackground,
    required this.title,
    required this.text,
    this.iconColor = AppColors.white,
    this.rowBackground = AppColors.gray100,
  });

  final IconData icon;
  final Color iconBackground;
  final Color iconColor;
  final Color rowBackground;
  final String title;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: MergeSemantics(
        child: Container(
          padding: const EdgeInsets.all(AppSpace.s4),
          decoration: BoxDecoration(color: rowBackground, borderRadius: BorderRadius.circular(20)),
          child: Row(
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(color: iconBackground, borderRadius: BorderRadius.circular(16)),
                child: Icon(icon, size: 28, color: iconColor),
              ),
              const SizedBox(width: AppSpace.s4),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: AppText.mRow.copyWith(color: AppColors.navy, fontSize: 20)),
                    const SizedBox(height: 2),
                    Text(text, style: AppText.mBody.copyWith(color: AppColors.muted, fontSize: 16)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
