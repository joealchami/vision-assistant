import 'package:flutter/material.dart';

import '../app_settings.dart';
import '../services/permission_service.dart';
import '../theme/app_colors.dart';
import '../theme/app_icons.dart';
import '../theme/app_sizes.dart';
import '../theme/app_text.dart';
import '../voice/speaker.dart';
import '../voice/voice_prompts.dart';
import '../widgets/big_button.dart';

/// Design screens 4 and 4b.
/// - blocked = false: explains why, then "Allow" shows the phone's popups.
/// - blocked = true:  the permission is off in the phone's Settings.
class PermissionScreen extends StatefulWidget {
  const PermissionScreen({
    super.key,
    required this.blocked,
    required this.onAllow,
    required this.onCheckAgain,
  });

  final bool blocked;
  final VoidCallback onAllow;
  final VoidCallback onCheckAgain;

  @override
  State<PermissionScreen> createState() => _PermissionScreenState();
}

class _PermissionScreenState extends State<PermissionScreen> {
  @override
  void initState() {
    super.initState();
    // Read the screen aloud as soon as it appears.
    WidgetsBinding.instance.addPostFrameCallback((_) => _speak());
  }

  Future<void> _speak() async {
    final id = widget.blocked ? PromptId.permissionBlocked : PromptId.permissionExplain;
    await Speaker.instance.configure(language: AppSettings.language, speed: AppSettings.speechSpeed);
    await Speaker.instance.say(VoicePrompts.get(id, AppSettings.language), priority: SpeechPriority.answer);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(AppSpace.s5, AppSpace.s6, AppSpace.s5, AppSpace.s8),
          child: widget.blocked ? _blocked() : _ask(),
        ),
      ),
    );
  }

  // ---------- Screen 4: first time ----------
  Widget _ask() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: ListView(
            children: [
              _bigIcon(Icons.verified_user_outlined, AppColors.navy, AppColors.white),
              const SizedBox(height: AppSpace.s4),
              Semantics(
                header: true,
                child: Text('Your permission first', style: AppText.mTitle.copyWith(color: AppColors.navy)),
              ),
              const SizedBox(height: AppSpace.s2),
              Text(
                'The app never uses the camera or microphone without your permission. This screen is read aloud.',
                style: AppText.mBody.copyWith(color: AppColors.muted),
              ),
              const SizedBox(height: AppSpace.s4),
              _row(AppIcons.camera, 'Camera', 'To see what is in front of you'),
              const SizedBox(height: AppSpace.s3),
              _row(AppIcons.mic, 'Microphone', 'To hear your questions. Optional.'),
              const SizedBox(height: AppSpace.s4),
              Container(
                padding: const EdgeInsets.all(AppSpace.s4),
                decoration: BoxDecoration(
                  color: AppColors.sunTint,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.lock_outline_rounded, color: AppColors.navy),
                    const SizedBox(width: AppSpace.s3),
                    Expanded(
                      child: Text(
                        'Photos are only used to describe the scene. They are saved in your private history, '
                        'which only you and the family you invite can see.',
                        style: AppText.mCaption.copyWith(color: AppColors.navy),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpace.s4),
        BigButton(label: 'Allow', onPressed: widget.onAllow),
        const SizedBox(height: AppSpace.s3),
        Text(
          'Your phone will then ask you to confirm',
          textAlign: TextAlign.center,
          style: AppText.mCaption.copyWith(color: AppColors.muted),
        ),
      ],
    );
  }

  // ---------- Screen 4b: permission turned off ----------
  Widget _blocked() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: ListView(
            children: [
              _bigIcon(Icons.no_photography_outlined, AppColors.redTint, AppColors.red),
              const SizedBox(height: AppSpace.s4),
              Semantics(
                header: true,
                child: Text('The camera is off', style: AppText.mTitle.copyWith(color: AppColors.navy)),
              ),
              const SizedBox(height: AppSpace.s2),
              Text(
                'The camera permission is turned off for this app, so it cannot describe what is in front of you.',
                style: AppText.mBody.copyWith(color: AppColors.muted),
              ),
              const SizedBox(height: AppSpace.s4),
              Container(
                padding: const EdgeInsets.all(AppSpace.s4),
                decoration: BoxDecoration(
                  color: AppColors.gray100,
                  borderRadius: BorderRadius.circular(AppRadius.lg),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('To turn it on', style: AppText.mRow.copyWith(color: AppColors.navy, fontSize: 17)),
                    const SizedBox(height: AppSpace.s3),
                    _numbered(1, 'Tap Open phone settings below'),
                    _numbered(2, 'Open Permissions, then Camera, and choose Allow'),
                    _numbered(3, 'Come back to the app. It checks again by itself.'),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpace.s4),
        BigButton(label: 'Open phone settings', onPressed: PermissionService.openPhoneSettings),
        const SizedBox(height: AppSpace.s3),
        BigButton(label: 'Check again', variant: BigButtonVariant.secondary, onPressed: widget.onCheckAgain),
      ],
    );
  }

  // ---------- Small building blocks ----------
  Widget _bigIcon(IconData icon, Color background, Color foreground) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        width: 72,
        height: 72,
        decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(AppRadius.lg)),
        child: Icon(icon, size: 36, color: foreground),
      ),
    );
  }

  Widget _row(IconData icon, String title, String subtitle) {
    return MergeSemantics(
      child: Container(
        padding: const EdgeInsets.all(AppSpace.s4),
        decoration: BoxDecoration(color: AppColors.gray100, borderRadius: BorderRadius.circular(AppRadius.lg)),
        child: Row(
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(color: AppColors.tealTint, borderRadius: BorderRadius.circular(AppRadius.md)),
              child: Icon(icon, color: AppColors.teal, size: 26),
            ),
            const SizedBox(width: AppSpace.s4),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: AppText.mRow.copyWith(color: AppColors.navy)),
                  Text(subtitle, style: AppText.mCaption.copyWith(color: AppColors.muted)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _numbered(int number, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.s3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 14,
            backgroundColor: AppColors.navy,
            child: Text('$number', style: const TextStyle(color: AppColors.white, fontWeight: FontWeight.w700)),
          ),
          const SizedBox(width: AppSpace.s3),
          Expanded(child: Text(text, style: AppText.mBody.copyWith(color: AppColors.charcoal))),
        ],
      ),
    );
  }
}
