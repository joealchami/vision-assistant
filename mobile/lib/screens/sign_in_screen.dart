import 'package:flutter/material.dart';

import '../app_settings.dart';
import '../theme/app_colors.dart';
import '../theme/app_icons.dart';
import '../theme/app_sizes.dart';
import '../theme/app_text.dart';
import '../voice/speaker.dart';
import '../voice/voice_prompts.dart';
import '../widgets/big_button.dart';
import 'email_sign_in_screen.dart';

/// Design screen 1: Sign in.
/// Navy top with the app name, white sheet at the bottom with the two ways in.
class SignInScreen extends StatefulWidget {
  const SignInScreen({super.key});

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await Speaker.instance.configure(language: AppSettings.language, speed: AppSettings.speechSpeed);
      await Speaker.instance.say(
        VoicePrompts.get(PromptId.signinOpen, AppSettings.language),
        priority: SpeechPriority.answer,
      );
    });
  }

  void _openEmail() {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const EmailSignInScreen()));
  }

  void _google() {
    // Step 5.4 B adds Google sign-in (it needs extra Firebase setup first).
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Google sign-in comes in step 5.4 B. Use Sign in with email for now.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.navy,
      body: Column(
        children: [
          // ---------- Top: app mark, name, promise ----------
          Expanded(
            child: SafeArea(
              bottom: false,
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(AppSpace.s6),
                  child: Column(
                    children: [
                      Container(
                        width: 104,
                        height: 104,
                        decoration: BoxDecoration(
                          color: AppColors.teal,
                          borderRadius: BorderRadius.circular(AppRadius.xl),
                        ),
                        child: const Icon(AppIcons.appMark, size: 56, color: AppColors.white),
                      ),
                      const SizedBox(height: AppSpace.s4),
                      Semantics(
                        header: true,
                        child: Text(
                          'Vision Assistant',
                          textAlign: TextAlign.center,
                          style: AppText.mTitle.copyWith(color: AppColors.white, fontSize: 36),
                        ),
                      ),
                      const SizedBox(height: AppSpace.s4),
                      Text(
                        'Point your phone. Hear what is in front of you.',
                        textAlign: TextAlign.center,
                        style: AppText.mBody.copyWith(color: AppColors.hairline, fontSize: 19),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),

          // ---------- Bottom sheet: the two ways in ----------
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
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  BigButton(
                    label: 'Continue with Google',
                    icon: Icons.account_circle_outlined,
                    onPressed: _google,
                  ),
                  const SizedBox(height: 14),
                  BigButton(
                    label: 'Sign in with email',
                    variant: BigButtonVariant.secondary,
                    onPressed: _openEmail,
                  ),
                  const SizedBox(height: 14),
                  ExcludeSemantics(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(AppIcons.spoken, size: 18, color: AppColors.muted),
                        const SizedBox(width: AppSpace.s2),
                        Flexible(
                          child: Text(
                            'Voice guidance is on · this screen is read aloud',
                            textAlign: TextAlign.center,
                            style: AppText.mCaption.copyWith(color: AppColors.muted),
                          ),
                        ),
                      ],
                    ),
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
