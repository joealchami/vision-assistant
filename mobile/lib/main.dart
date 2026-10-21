import 'package:flutter/material.dart';

import 'theme/app_colors.dart';
import 'theme/app_sizes.dart';
import 'theme/app_text.dart';
import 'theme/app_theme.dart';
import 'voice/haptics.dart';
import 'voice/morse.dart';
import 'voice/speaker.dart';
import 'voice/voice_prompts.dart';
import 'widgets/alert_banner.dart';
import 'widgets/answer_sheet.dart';
import 'widgets/big_button.dart';
import 'widgets/morse_display.dart';
import 'widgets/object_overlay.dart';
import 'widgets/option_choice.dart';
import 'widgets/option_switch.dart';
import 'widgets/watching_pill.dart';

void main() {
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
      home: const ComponentGallery(),
    );
  }
}

/// A test page that shows every widget from the design system.
/// Compare it with the design canvas, then replace it with the real screens.
class ComponentGallery extends StatefulWidget {
  const ComponentGallery({super.key});

  @override
  State<ComponentGallery> createState() => _ComponentGalleryState();
}

class _ComponentGalleryState extends State<ComponentGallery> {
  AppLanguage _language = AppLanguage.en;
  SpeechSpeed _speed = SpeechSpeed.normal;
  bool _alerts = true;
  bool _watching = true;
  int _morseIndex = -1;

  static const _morseMessage = 'DOOR R 3';

  static const _sampleObjects = [
    DetectedObject(
      name: 'Chair',
      position: 'left',
      distanceM: 1,
      box: Rect.fromLTRB(0.08, 0.45, 0.26, 0.85),
    ),
    DetectedObject(
      name: 'Table',
      position: 'center',
      distanceM: 2,
      box: Rect.fromLTRB(0.30, 0.42, 0.70, 0.70),
    ),
  ];

  Future<void> _speak(String id, {Map<String, String> values = const {}, SpeechPriority priority = SpeechPriority.answer}) async {
    await Speaker.instance.configure(language: _language, speed: _speed);
    await Speaker.instance.say(VoicePrompts.get(id, _language, values), priority: priority);
  }

  void _playMorse() {
    MorseVibrator.instance.play(
      _morseMessage,
      speed: MorseSpeed.slow,
      onLetter: (index) {
        if (!mounted) return;
        setState(() => _morseIndex = index);
      },
    );
  }

  @override
  void dispose() {
    MorseVibrator.instance.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(AppSpace.s4),
          children: [
            Text('Component gallery', style: AppText.mTitle.copyWith(color: AppColors.navy)),
            const SizedBox(height: AppSpace.s1),
            Text(
              'Every widget from the design system. Tap the buttons to hear the voice prompts.',
              style: AppText.mBody.copyWith(color: AppColors.muted),
            ),
            const SizedBox(height: AppSpace.s6),

            _label('Big buttons'),
            BigButton(
              label: 'Done, open the camera',
              onPressed: () {
                Haptics.tap();
                _speak(PromptId.optionsDone);
              },
            ),
            const SizedBox(height: AppSpace.s3),
            BigButton(
              label: 'Sign in with email',
              variant: BigButtonVariant.secondary,
              onPressed: () => _speak(PromptId.signinOk),
            ),
            const SizedBox(height: AppSpace.s3),
            BigButton(
              label: 'Sign out',
              variant: BigButtonVariant.danger,
              onPressed: () => _speak(PromptId.signedOut),
            ),
            const SizedBox(height: AppSpace.s6),

            _label('Option choice and switch'),
            OptionChoice<AppLanguage>(
              title: 'Language',
              options: AppLanguage.values,
              labelOf: (l) => switch (l) {
                AppLanguage.en => 'English',
                AppLanguage.ar => 'العربية',
                AppLanguage.fr => 'Français',
              },
              selected: _language,
              onChanged: (l) {
                setState(() => _language = l);
                _speak(PromptId.optionsOpen);
              },
            ),
            const SizedBox(height: AppSpace.s3),
            OptionChoice<SpeechSpeed>(
              title: 'Speaking speed',
              options: SpeechSpeed.values,
              labelOf: (s) => switch (s) {
                SpeechSpeed.slow => 'Slow',
                SpeechSpeed.normal => 'Normal',
                SpeechSpeed.fast => 'Fast',
              },
              selected: _speed,
              onChanged: (s) => setState(() => _speed = s),
            ),
            const SizedBox(height: AppSpace.s3),
            OptionSwitch(
              title: 'Obstacle alerts',
              hint: 'Warns about stairs and objects in your way',
              value: _alerts,
              onChanged: (v) => setState(() => _alerts = v),
            ),
            const SizedBox(height: AppSpace.s6),

            _label('Alert banner'),
            GestureDetector(
              onTap: () {
                Haptics.stop();
                _speak(
                  PromptId.alertStop,
                  values: {
                    'hazard': switch (_language) {
                      AppLanguage.en => 'Stairs going down',
                      AppLanguage.ar => 'يوجد درج نازل',
                      AppLanguage.fr => 'Un escalier qui descend',
                    },
                    'distance': '1',
                  },
                  priority: SpeechPriority.alert,
                );
              },
              child: const AlertBanner(
                level: AlertLevel.stop,
                message: 'Stairs going down, about 1 meter ahead.',
              ),
            ),
            const SizedBox(height: AppSpace.s3),
            const AlertBanner(
              level: AlertLevel.careful,
              message: 'A chair in your path, about 1 meter.',
              showMeta: false,
            ),
            const SizedBox(height: AppSpace.s6),

            _label('Live watching pill'),
            Align(
              alignment: Alignment.centerLeft,
              child: _watching
                  ? WatchingPill(
                      viewerName: 'Mira',
                      onStop: () {
                        setState(() => _watching = false);
                        _speak(PromptId.sharingStopped);
                      },
                    )
                  : TextButton(
                      onPressed: () {
                        setState(() => _watching = true);
                        _speak(PromptId.watchingStarted, values: {'name': 'Mira'});
                      },
                      child: const Text('Show the pill again'),
                    ),
            ),
            const SizedBox(height: AppSpace.s6),

            _label('Vibration mode (Morse)'),
            MorseDisplay(
              text: _morseMessage,
              currentIndex: _morseIndex,
              meaning: 'A door on your right, about 3 meters away.',
            ),
            const SizedBox(height: AppSpace.s3),
            BigButton(
              label: 'Vibrate "$_morseMessage"',
              variant: BigButtonVariant.secondary,
              onPressed: _playMorse,
            ),
            const SizedBox(height: AppSpace.s6),

            _label('Live screen: camera, objects and answer sheet'),
            ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.lg),
              child: Container(
                color: AppColors.camera,
                child: Column(
                  children: [
                    const SizedBox(
                      height: 260,
                      child: Padding(
                        padding: EdgeInsets.only(top: 40),
                        child: ObjectOverlay(objects: _sampleObjects),
                      ),
                    ),
                    AnswerSheet(
                      text: 'In front of you: 1 table and 5 chairs. A chair is about 1 meter to your left.',
                      onAsk: () {
                        Haptics.listening();
                        _speak(PromptId.listening);
                      },
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: AppSpace.s8),
          ],
        ),
      ),
    );
  }

  Widget _label(String text) => Padding(
        padding: const EdgeInsets.only(bottom: AppSpace.s3),
        child: Text(text, style: AppText.mCaption.copyWith(color: AppColors.muted, fontWeight: FontWeight.w700)),
      );
}
