import 'dart:async';

import 'package:flutter/material.dart';

import '../app_settings.dart';
import '../services/command_api.dart';
import '../services/settings_store.dart';
import '../theme/app_colors.dart';
import '../theme/app_icons.dart';
import '../theme/app_sizes.dart';
import '../theme/app_text.dart';
import '../voice/speaker.dart';
import '../voice/voice_control.dart';
import '../voice/voice_prompts.dart';
import '../widgets/big_button.dart';

/// Design screen 4c. Only shown when "Ask before starting the camera"
/// is ON in Settings (it is OFF by default).
///
/// Step 6.14: a blind user cannot look for the Start button, so the app says
/// "Say start, or tap anywhere": the WHOLE screen is the button, and saying
/// "start" / "يلا" / "démarre" (or any question) opens the camera too.
class StartConfirmScreen extends StatefulWidget {
  const StartConfirmScreen({super.key, required this.onStart});

  final VoidCallback onStart;

  @override
  State<StartConfirmScreen> createState() => _StartConfirmScreenState();
}

class _StartConfirmScreenState extends State<StartConfirmScreen> {
  // Any sentence opens the camera at once (no server): "start", "يلا", "démarre"...
  late final VoiceControl _voice =
      VoiceControl(screen: 'start', sessionId: () => 'start', onResult: _onVoice, askServer: false);
  bool _started = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await Speaker.instance.configure(language: AppSettings.language, speed: AppSettings.speechSpeed);
      await _askToStart();
      _voice.start(); // after the question, so it does not hear itself
    });
  }

  @override
  void dispose() {
    unawaited(_voice.dispose());
    super.dispose();
  }

  Future<void> _askToStart() => Speaker.instance.say(
        VoicePrompts.get(PromptId.startCameraAsk, AppSettings.language),
        priority: SpeechPriority.answer,
      );

  Future<void> _start() async {
    if (_started) return;
    _started = true;
    // Step 6.23: the microphone must be FREE before the live screen opens it, else the live
    // screen's voice control may record only silence.
    await _voice.dispose();
    widget.onStart();
  }

  Future<void> _onVoice(CommandResult r) async {
    final newLanguage = r.intent == 'set_language' ? r.value : (r.languageChanged ? r.language : null);
    if (newLanguage != null && newLanguage != AppSettings.language.name) {
      for (final l in AppLanguage.values) {
        if (l.name == newLanguage) AppSettings.language = l;
      }
      SettingsStore.save();
      await Speaker.instance.configure(language: AppSettings.language, speed: AppSettings.speechSpeed);
      await Speaker.instance.say(
        VoicePrompts.get(PromptId.voiceLanguage, AppSettings.language),
        priority: SpeechPriority.answer,
      );
      if (r.intent == 'set_language') {
        await _askToStart(); // the question again, in the new language
        return;
      }
    }
    switch (r.intent) {
      case 'start_camera' || 'question':
        _start();
      case 'help':
        await _askToStart();
      default:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.navy,
      // The whole screen is the Start button (step 6.14).
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _start,
        child: Column(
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
                  BigButton(label: 'Start', variant: BigButtonVariant.hero, onPressed: _start),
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
      ),
    );
  }
}
