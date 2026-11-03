import 'package:flutter/material.dart';

import '../app_settings.dart';
import '../theme/app_colors.dart';
import '../theme/app_icons.dart';
import '../theme/app_sizes.dart';
import '../theme/app_text.dart';
import '../voice/speaker.dart';
import '../voice/voice_prompts.dart';
import '../widgets/big_button.dart';
import '../widgets/option_choice.dart';

/// Design screen 3: Choose your options (first time only).
/// Each choice is applied at once and read aloud. Saved when the user taps Done.
class OptionsScreen extends StatefulWidget {
  const OptionsScreen({super.key, required this.onDone});

  final VoidCallback onDone;

  @override
  State<OptionsScreen> createState() => _OptionsScreenState();
}

class _OptionsScreenState extends State<OptionsScreen> {
  static const _languageNames = {
    AppLanguage.en: 'English',
    AppLanguage.ar: 'العربية',
    AppLanguage.fr: 'Français',
  };
  static const _receiveNames = {
    ReceiveBy.voice: 'Voice',
    ReceiveBy.vibration: 'Vibration',
    ReceiveBy.both: 'Both',
  };
  static const _askNames = {
    AskMode.doubleTap: 'Double-tap the screen',
    AskMode.holdButton: 'Hold the big button',
    AskMode.volumeButton: 'Press a volume button',
  };
  static const _speedNames = {
    SpeechSpeed.slow: 'Slow',
    SpeechSpeed.normal: 'Normal',
    SpeechSpeed.fast: 'Fast',
  };

  /// Automatic description: off, or every 2 / 3 / 5 seconds.
  /// (The design shows 1 s, but the AI runs on a laptop CPU: 2 s is the
  /// fastest that stays reliable, as agreed in the API contract.)
  static const _intervals = [0, 2, 3, 5];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _say(PromptId.optionsOpen));
  }

  void _say(String promptId, [Map<String, String> values = const {}]) {
    Speaker.instance.say(
      VoicePrompts.get(promptId, AppSettings.language, values),
      priority: SpeechPriority.answer,
    );
  }

  /// Applies a choice, then says "<option>, selected." in the chosen language and speed.
  Future<void> _choose(VoidCallback apply, String label) async {
    setState(apply);
    await Speaker.instance.configure(language: AppSettings.language, speed: AppSettings.speechSpeed);
    _say(PromptId.optionSelected, {'option': label});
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
                      child: Text('Choose your options', style: AppText.mTitle.copyWith(color: AppColors.navy)),
                    ),
                    const SizedBox(height: AppSpace.s1),
                    Text(
                      'Each choice is read aloud. You can change them later in Settings.',
                      style: AppText.mBody.copyWith(color: AppColors.muted, fontSize: 16),
                    ),
                    const SizedBox(height: AppSpace.s4),
                    OptionChoice<AppLanguage>(
                      title: 'Language',
                      options: AppLanguage.values,
                      labelOf: (v) => _languageNames[v]!,
                      selected: AppSettings.language,
                      onChanged: (v) => _choose(() => AppSettings.language = v, _languageNames[v]!),
                    ),
                    const SizedBox(height: AppSpace.s3),
                    OptionChoice<ReceiveBy>(
                      title: 'Receive information by',
                      options: ReceiveBy.values,
                      labelOf: (v) => _receiveNames[v]!,
                      selected: AppSettings.receiveBy,
                      onChanged: (v) => _choose(() => AppSettings.receiveBy = v, _receiveNames[v]!),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(AppSpace.s2, AppSpace.s2, AppSpace.s2, 0),
                      child: Text(
                        'Vibration spells words letter by letter, for users who cannot hear.',
                        style: AppText.mCaption.copyWith(color: AppColors.muted),
                      ),
                    ),
                    const SizedBox(height: AppSpace.s3),
                    _askChoice(),
                    const SizedBox(height: AppSpace.s3),
                    OptionChoice<int>(
                      title: 'Describe automatically',
                      options: _intervals,
                      labelOf: (v) => v == 0 ? 'Off' : '$v s',
                      selected: _intervals.contains(AppSettings.describeEverySec) ? AppSettings.describeEverySec : 2,
                      onChanged: (v) => _choose(
                        () => AppSettings.describeEverySec = v,
                        v == 0 ? 'Off' : '$v seconds',
                      ),
                    ),
                    const SizedBox(height: AppSpace.s3),
                    OptionChoice<SpeechSpeed>(
                      title: 'Speaking speed',
                      options: SpeechSpeed.values,
                      labelOf: (v) => _speedNames[v]!,
                      selected: AppSettings.speechSpeed,
                      onChanged: (v) => _choose(() => AppSettings.speechSpeed = v, _speedNames[v]!),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpace.s3),
              BigButton(
                label: 'Done, open the camera',
                icon: AppIcons.camera,
                onPressed: () {
                  _say(PromptId.optionsDone);
                  widget.onDone();
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// "To ask a question": three long labels, so one per line (like the design).
  Widget _askChoice() {
    return Container(
      padding: const EdgeInsets.fromLTRB(18, AppSpace.s4, 18, AppSpace.s4),
      decoration: BoxDecoration(color: AppColors.gray100, borderRadius: BorderRadius.circular(AppRadius.lg)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text('To ask a question', style: AppText.mRow.copyWith(color: AppColors.navy)),
          ),
          const SizedBox(height: AppSpace.s3),
          for (final mode in AskMode.values) ...[
            _askButton(mode),
            if (mode != AskMode.values.last) const SizedBox(height: AppSpace.s2),
          ],
        ],
      ),
    );
  }

  Widget _askButton(AskMode mode) {
    final selected = AppSettings.askMode == mode;
    final label = _askNames[mode]!;
    return Semantics(
      selected: selected,
      button: true,
      label: 'To ask a question, $label',
      excludeSemantics: true,
      child: SizedBox(
        height: 56,
        child: TextButton(
          onPressed: () => _choose(() => AppSettings.askMode = mode, label),
          style: TextButton.styleFrom(
            backgroundColor: selected ? AppColors.sun : AppColors.white,
            foregroundColor: AppColors.navy,
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.s4),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(color: selected ? AppColors.sun : AppColors.border),
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: AppText.mBody.copyWith(fontWeight: selected ? FontWeight.w700 : FontWeight.w400),
                ),
              ),
              if (selected) const Icon(AppIcons.check, color: AppColors.navy),
            ],
          ),
        ),
      ),
    );
  }
}
