import 'package:flutter/material.dart';

import '../app_settings.dart';
import '../services/auth_service.dart';
import '../services/settings_store.dart';
import '../settings_labels.dart';
import '../theme/app_colors.dart';
import '../theme/app_icons.dart';
import '../theme/app_sizes.dart';
import '../theme/app_text.dart';
import '../voice/morse.dart';
import '../voice/speaker.dart';
import '../voice/voice_prompts.dart';
import '../widgets/ask_mode_choice.dart';
import '../widgets/option_choice.dart';
import '../widgets/option_switch.dart';
import 'morse_screen.dart';
import 'tips_screen.dart';

/// Design screen 8: Settings.
/// Every change is applied at once, read aloud, and saved in Firebase.
/// Closes with true when the user taps "Sign out" (the live screen signs out).
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  /// Remembers the interval when "Describe automatically" is switched off and on again.
  late int _lastInterval =
      SettingsLabels.intervals.contains(AppSettings.describeEverySec) ? AppSettings.describeEverySec : 2;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _say(PromptId.settingsOpen));
  }

  void _say(String promptId, [Map<String, String> values = const {}]) {
    Speaker.instance.say(
      VoicePrompts.get(promptId, AppSettings.language, values),
      priority: SpeechPriority.answer,
    );
  }

  /// Applies a change, saves it, then says "setting, value." with the new voice settings.
  Future<void> _change(VoidCallback apply, String setting, String value) async {
    setState(apply);
    SettingsStore.save();
    await Speaker.instance.configure(language: AppSettings.language, speed: AppSettings.speechSpeed);
    _say(PromptId.settingChanged, {'setting': setting, 'value': value});
  }

  String _onOff(bool v) => v ? 'On' : 'Off';

  void _signOut() {
    _say(PromptId.signedOut);
    Navigator.of(context).pop(true); // the live screen does the sign out
  }

  void _openMorse() {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const MorseScreen()));
  }

  /// "DOOR L 2" at this speed takes about N seconds (shown under the speed choice).
  String _exampleSeconds(MorseSpeed speed) =>
      (Morse.durationMs('DOOR L 2', speed) / 1000).round().toString();

  void _hearGuide() {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (routeContext) => TipsScreen(onNext: () => Navigator.of(routeContext).pop()),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final user = AuthService.currentUser;
    final autoOn = AppSettings.describeEverySec > 0;

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(AppSpace.s4, AppSpace.s5, AppSpace.s4, AppSpace.s8),
          children: [
            // ---------- Header: back + title ----------
            Row(
              children: [
                Semantics(
                  button: true,
                  label: 'Back to live',
                  child: SizedBox(
                    width: 56,
                    height: 56,
                    child: Material(
                      color: AppColors.navy,
                      borderRadius: BorderRadius.circular(18),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(18),
                        onTap: () => Navigator.of(context).pop(false),
                        child: const Icon(AppIcons.back, color: AppColors.white, size: 30),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Semantics(
                  header: true,
                  child: Text('Settings', style: AppText.mTitle.copyWith(color: AppColors.navy)),
                ),
              ],
            ),
            const SizedBox(height: AppSpace.s4),

            OptionChoice<AppLanguage>(
              title: 'Language',
              options: AppLanguage.values,
              labelOf: (v) => SettingsLabels.language[v]!,
              selected: AppSettings.language,
              onChanged: (v) => _change(() => AppSettings.language = v, 'Language', SettingsLabels.language[v]!),
            ),
            _gap,
            OptionChoice<SpeechSpeed>(
              title: 'Speaking speed',
              options: SpeechSpeed.values,
              labelOf: (v) => SettingsLabels.speed[v]!,
              selected: AppSettings.speechSpeed,
              onChanged: (v) => _change(() => AppSettings.speechSpeed = v, 'Speaking speed', SettingsLabels.speed[v]!),
            ),
            _gap,
            AskModeChoice(
              selected: AppSettings.askMode,
              onChanged: (v) => _change(() => AppSettings.askMode = v, 'To ask a question', SettingsLabels.askMode[v]!),
            ),
            _gap,
            OptionSwitch(
              title: 'Describe automatically',
              hint: 'Speaks without tapping',
              value: autoOn,
              onChanged: (v) => _change(
                () => AppSettings.describeEverySec = v ? _lastInterval : 0,
                'Describe automatically',
                _onOff(v),
              ),
            ),
            if (autoOn) ...[
              const SizedBox(height: AppSpace.s2),
              OptionChoice<int>(
                title: 'How often',
                options: SettingsLabels.intervals,
                labelOf: (v) => 'Every $v s',
                selected: _lastInterval,
                onChanged: (v) => _change(() {
                  _lastInterval = v;
                  AppSettings.describeEverySec = v;
                }, 'Describe automatically', 'every $v seconds'),
              ),
            ],
            _gap,
            OptionChoice<Detail>(
              title: 'How much to say',
              options: Detail.values,
              labelOf: (v) => SettingsLabels.detail[v]!,
              selected: AppSettings.detail,
              onChanged: (v) => _change(() => AppSettings.detail = v, 'How much to say', SettingsLabels.detail[v]!),
            ),
            _gap,
            OptionSwitch(
              title: 'Obstacle alerts',
              hint: 'Warns about stairs, walls and objects in your way',
              value: AppSettings.obstacleAlerts,
              onChanged: (v) => _change(() => AppSettings.obstacleAlerts = v, 'Obstacle alerts', _onOff(v)),
            ),
            _gap,
            OptionSwitch(
              title: 'Vibration',
              value: AppSettings.vibrate,
              onChanged: (v) => _change(() => AppSettings.vibrate = v, 'Vibration', _onOff(v)),
            ),
            _gap,
            OptionSwitch(
              title: 'Ask before starting the camera',
              hint: 'Confirm each time the app opens',
              value: AppSettings.askBeforeStartingCamera,
              onChanged: (v) => _change(
                () => AppSettings.askBeforeStartingCamera = v,
                'Ask before starting the camera',
                _onOff(v),
              ),
            ),
            _gap,
            _vibrationModeCard(),
            _gap,
            OptionSwitch(
              title: 'Let family watch live',
              hint: 'You hear who starts watching',
              value: AppSettings.letFamilyWatch,
              onChanged: (v) => _change(() => AppSettings.letFamilyWatch = v, 'Let family watch live', _onOff(v)),
            ),
            _gap,
            _rowButton('Hear the guide again', _hearGuide),
            _gap,
            _accountBox(user?.displayName ?? user?.email ?? 'Signed in'),
          ],
        ),
      ),
    );
  }

  static const _gap = SizedBox(height: AppSpace.s3);

  /// Vibration mode (design: a yellow card): how to receive information,
  /// the Morse speed, and the practice screen (step 6.3c).
  Widget _vibrationModeCard() {
    return Container(
      padding: const EdgeInsets.fromLTRB(18, AppSpace.s4, 18, AppSpace.s4),
      decoration: BoxDecoration(
        color: AppColors.sunTint,
        border: Border.all(color: AppColors.sun),
        borderRadius: BorderRadius.circular(AppRadius.lg),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Vibration mode', style: AppText.mRow.copyWith(color: AppColors.navy)),
          const SizedBox(height: 2),
          Text(
            'For users who cannot hear. Spells words letter by letter.',
            style: AppText.mCaption.copyWith(color: AppColors.muted),
          ),
          const SizedBox(height: AppSpace.s3),
          OptionChoice<ReceiveBy>(
            title: 'Receive information by',
            options: ReceiveBy.values,
            labelOf: (v) => SettingsLabels.receiveBy[v]!,
            selected: AppSettings.receiveBy,
            onChanged: (v) =>
                _change(() => AppSettings.receiveBy = v, 'Receive information by', SettingsLabels.receiveBy[v]!),
          ),
          const SizedBox(height: AppSpace.s2),
          OptionChoice<MorseSpeed>(
            title: 'Morse speed',
            options: MorseSpeed.values,
            labelOf: (v) => SettingsLabels.morseSpeed[v]!,
            selected: AppSettings.morseSpeed,
            onChanged: (v) => _change(() => AppSettings.morseSpeed = v, 'Morse speed', SettingsLabels.morseSpeed[v]!),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(AppSpace.s2, AppSpace.s2, AppSpace.s2, 0),
            child: Text(
              'A message like "DOOR L 2" takes about ${_exampleSeconds(AppSettings.morseSpeed)} seconds.',
              style: AppText.mCaption.copyWith(color: AppColors.muted),
            ),
          ),
          const SizedBox(height: AppSpace.s3),
          _rowButton('Practice Morse', _openMorse),
        ],
      ),
    );
  }

  Widget _rowButton(String label, VoidCallback onTap) {
    return Material(
      color: AppColors.gray100,
      borderRadius: BorderRadius.circular(AppRadius.lg),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.lg),
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 72),
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: Row(
            children: [
              Expanded(child: Text(label, style: AppText.mRow.copyWith(color: AppColors.navy))),
              const Icon(Icons.chevron_right_rounded, color: AppColors.navy),
            ],
          ),
        ),
      ),
    );
  }

  Widget _accountBox(String name) {
    return Container(
      decoration: BoxDecoration(color: AppColors.gray100, borderRadius: BorderRadius.circular(AppRadius.lg)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name, style: AppText.mRow.copyWith(color: AppColors.navy)),
                const SizedBox(height: 2),
                Text(
                  'Your history is saved on the web dashboard',
                  style: AppText.mCaption.copyWith(color: AppColors.muted),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: AppColors.hairline),
          SizedBox(
            height: 60,
            child: TextButton(
              onPressed: _signOut,
              style: TextButton.styleFrom(
                foregroundColor: AppColors.red,
                alignment: Alignment.centerLeft,
                padding: const EdgeInsets.symmetric(horizontal: 18),
              ),
              child: Text('Sign out', style: AppText.mRow.copyWith(color: AppColors.red)),
            ),
          ),
        ],
      ),
    );
  }
}
