import 'package:flutter/material.dart';

import '../app_settings.dart';
import '../settings_labels.dart';
import '../theme/app_colors.dart';
import '../theme/app_icons.dart';
import '../theme/app_sizes.dart';
import '../theme/app_text.dart';
import '../voice/morse.dart';
import '../voice/morse_teller.dart';
import '../voice/speaker.dart';
import '../widgets/big_button.dart';
import '../widgets/morse_display.dart';

/// Vibration mode: practice (step 6.3c). Opened from Settings.
///
/// The user (or a helper) taps a letter, a word or a message to feel it,
/// at the Morse speed chosen in Settings. If the user also receives by voice,
/// the app says what is being vibrated.
class MorseScreen extends StatefulWidget {
  const MorseScreen({super.key});

  @override
  State<MorseScreen> createState() => _MorseScreenState();
}

class _MorseScreenState extends State<MorseScreen> {
  static const _characters = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';

  /// The messages the live screen can vibrate, with their meaning.
  static const _messages = {
    'OK': 'The camera started, or the server works again',
    'ERR': 'The server cannot be reached',
    'NONE': 'You tapped and nothing was found',
    'CLEAR': 'The danger is gone',
    'BLUR': 'The photo was too blurry',
    'WATCH': 'Someone from your family started watching live',
    'AGAIN': 'Your question was not understood: ask again',
    'ANS': 'An answer that cannot be spelled (for example in Arabic): switch to voice',
  };

  @override
  void dispose() {
    MorseTeller.instance.stop();
    super.dispose();
  }

  /// Vibrates [morse]; also says [spoken] if the user receives by voice too.
  void _play(String morse, {String? spoken, MorseAlert? alert}) {
    if (AppSettings.speaks && spoken != null) {
      Speaker.instance.say(spoken, priority: SpeechPriority.answer);
    }
    MorseTeller.instance.tell(morse, priority: SpeechPriority.answer, alert: alert);
  }

  String _seconds(String text) {
    final ms = Morse.durationMs(text, AppSettings.morseSpeed);
    return '${(ms / 1000).toStringAsFixed(1)} s';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ---------- Header + what is vibrating now (always visible) ----------
            Padding(
              padding: const EdgeInsets.fromLTRB(AppSpace.s4, AppSpace.s5, AppSpace.s4, 0),
              child: Row(
                children: [
                  _backButton(),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text('Morse practice', style: AppText.mTitle.copyWith(color: AppColors.navy)),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(AppSpace.s4, AppSpace.s3, AppSpace.s4, AppSpace.s3),
              child: _nowCard(),
            ),

            // ---------- Everything to practice ----------
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(AppSpace.s4, 0, AppSpace.s4, AppSpace.s8),
                children: [
                  Text(
                    'Speed: ${SettingsLabels.morseSpeed[AppSettings.morseSpeed]} '
                    '(change it in Settings). Short buzz = dot, long buzz = dash.',
                    style: AppText.mCaption.copyWith(color: AppColors.muted),
                  ),
                  const SizedBox(height: AppSpace.s4),
                  _sectionTitle('Letters and numbers'),
                  _characterGrid(),
                  const SizedBox(height: AppSpace.s5),
                  _sectionTitle('The words for objects'),
                  for (final entry in Morse.shortNames.entries)
                    _row(
                      title: entry.value,
                      subtitle: entry.key,
                      trailing: _seconds('${entry.value} C 2'),
                      onTap: () => _play('${entry.value} C 2', spoken: '${entry.key}, center, 2 meters'),
                    ),
                  Text(
                    'Each word is followed by the side (L left, C center, R right) and the distance in meters. '
                    'Tap a word to feel it with "C 2".',
                    style: AppText.mCaption.copyWith(color: AppColors.muted),
                  ),
                  const SizedBox(height: AppSpace.s5),
                  _sectionTitle('Messages'),
                  for (final entry in _messages.entries)
                    _row(
                      title: entry.key,
                      subtitle: entry.value,
                      trailing: _seconds(entry.key),
                      onTap: () => _play(entry.key, spoken: entry.value),
                    ),
                  const SizedBox(height: AppSpace.s5),
                  _sectionTitle('Alerts'),
                  _row(
                    title: 'Stop',
                    subtitle: 'One very long buzz (1.5 s), then the danger',
                    trailing: _seconds('STAIR C 1'),
                    onTap: () => _play('STAIR C 1', spoken: 'Stop alert, stairs ahead, 1 meter', alert: MorseAlert.stop),
                  ),
                  _row(
                    title: 'Careful',
                    subtitle: 'One long buzz (0.8 s), then the object',
                    trailing: _seconds('PERS C 1'),
                    onTap: () => _play('PERS C 1', spoken: 'Careful alert, person ahead, 1 meter', alert: MorseAlert.careful),
                  ),
                  const SizedBox(height: AppSpace.s5),
                  BigButton(
                    label: 'Stop vibrating',
                    variant: BigButtonVariant.secondary,
                    onPressed: () {
                      MorseTeller.instance.stop();
                      Speaker.instance.stop();
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _backButton() {
    return Semantics(
      button: true,
      label: 'Back to Settings',
      onTap: () => Navigator.of(context).pop(), // TalkBack double-tap (step 6.12)
      excludeSemantics: true,
      child: SizedBox(
        width: 56,
        height: 56,
        child: Material(
          color: AppColors.navy,
          borderRadius: BorderRadius.circular(18),
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: () => Navigator.of(context).pop(),
            child: const Icon(AppIcons.back, color: AppColors.white, size: 30),
          ),
        ),
      ),
    );
  }

  /// The letters being vibrated now (yellow = this letter), or a hint.
  Widget _nowCard() {
    return Container(
      constraints: const BoxConstraints(minHeight: 84),
      padding: const EdgeInsets.all(AppSpace.s3),
      decoration: BoxDecoration(
        color: AppColors.sunTint,
        border: Border.all(color: AppColors.sun),
        borderRadius: BorderRadius.circular(AppRadius.lg),
      ),
      child: ValueListenableBuilder<MorseNow>(
        valueListenable: MorseTeller.instance.now,
        builder: (context, now, _) {
          if (now.text.isEmpty) {
            return Center(
              child: Text(
                'Tap a letter, a word or a message to feel it.',
                textAlign: TextAlign.center,
                style: AppText.mBody.copyWith(color: AppColors.navy),
              ),
            );
          }
          return MorseDisplay(text: now.text, currentIndex: now.index);
        },
      ),
    );
  }

  Widget _sectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.s2),
      child: Semantics(
        header: true,
        child: Text(title, style: AppText.mRow.copyWith(color: AppColors.navy)),
      ),
    );
  }

  /// A to Z and 0 to 9: one big button each (56 px, easy to hit).
  Widget _characterGrid() {
    return Wrap(
      spacing: AppSpace.s2,
      runSpacing: AppSpace.s2,
      children: [
        for (final char in _characters.split(''))
          Semantics(
            button: true,
            label: 'Letter $char, ${Morse.describe(Morse.codeOf(char)!)}',
            excludeSemantics: true,
            onTap: () => _play(char, spoken: char), // TalkBack double-tap
            child: SizedBox(
              width: 56,
              height: 56,
              child: TextButton(
                onPressed: () => _play(char, spoken: char),
                style: TextButton.styleFrom(
                  backgroundColor: AppColors.white,
                  foregroundColor: AppColors.navy,
                  padding: EdgeInsets.zero,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                    side: const BorderSide(color: AppColors.border, width: 2),
                  ),
                ),
                child: Text(char, style: AppText.mRow.copyWith(fontSize: 22)),
              ),
            ),
          ),
      ],
    );
  }

  Widget _row({
    required String title,
    required String subtitle,
    required String trailing,
    required VoidCallback onTap,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.s2),
      child: Material(
        color: AppColors.gray100,
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.md),
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: AppTouch.row),
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.s4, vertical: AppSpace.s2),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: AppText.mRow.copyWith(color: AppColors.navy)),
                      Text(subtitle, style: AppText.mCaption.copyWith(color: AppColors.muted)),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpace.s3),
                Text(trailing, style: AppText.mCaption.copyWith(color: AppColors.muted)),
                const SizedBox(width: AppSpace.s2),
                const Icon(AppIcons.vibration, color: AppColors.navy),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
