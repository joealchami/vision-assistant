import 'package:flutter/material.dart';

import '../app_settings.dart';
import '../theme/app_colors.dart';
import '../theme/app_icons.dart';
import '../theme/app_sizes.dart';
import '../theme/app_text.dart';
import '../voice/speaker.dart';
import '../voice/voice_prompts.dart';
import '../settings_labels.dart';
import '../widgets/ask_mode_choice.dart';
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
  /// Automatic description: off, or every 2 / 3 / 5 seconds.
  static const _intervals = [0, ...SettingsLabels.intervals];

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
                      labelOf: (v) => SettingsLabels.language[v]!,
                      selected: AppSettings.language,
                      onChanged: (v) => _choose(() => AppSettings.language = v, SettingsLabels.language[v]!),
                    ),
                    const SizedBox(height: AppSpace.s3),
                    OptionChoice<ReceiveBy>(
                      title: 'Receive information by',
                      options: ReceiveBy.values,
                      labelOf: (v) => SettingsLabels.receiveBy[v]!,
                      selected: AppSettings.receiveBy,
                      onChanged: (v) => _choose(() => AppSettings.receiveBy = v, SettingsLabels.receiveBy[v]!),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(AppSpace.s2, AppSpace.s2, AppSpace.s2, 0),
                      child: Text(
                        'Vibration spells words letter by letter, for users who cannot hear.',
                        style: AppText.mCaption.copyWith(color: AppColors.muted),
                      ),
                    ),
                    const SizedBox(height: AppSpace.s3),
                    AskModeChoice(
                      selected: AppSettings.askMode,
                      onChanged: (v) => _choose(() => AppSettings.askMode = v, SettingsLabels.askMode[v]!),
                    ),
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
                      labelOf: (v) => SettingsLabels.speed[v]!,
                      selected: AppSettings.speechSpeed,
                      onChanged: (v) => _choose(() => AppSettings.speechSpeed = v, SettingsLabels.speed[v]!),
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
}
