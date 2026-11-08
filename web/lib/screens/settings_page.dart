import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../services/dashboard_data.dart';
import '../services/web_auth.dart';
import '../theme/app_colors.dart';
import '../theme/app_text.dart';

/// Web design "Settings": change the phone app's preferences from the computer
/// (easier for a helper setting it up for someone).
///
/// Every change is saved at once in users/{uid}.settings, with the SAME keys
/// and values as the phone (app_settings.dart -> toMap). The phone reads them
/// when the app opens.
///
/// Family access, emails and "Your data" come in step 6.5.
class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key, required this.uid});

  final String uid;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  /// The phone's defaults (app_settings.dart), used when a key is missing.
  static const Map<String, Object> _defaults = {
    'language': 'en',
    'speed': 'normal',
    'receiveBy': 'voice',
    'askMode': 'doubleTap',
    'detail': 'short',
    'alerts': true,
    'haptics': true,
    'intervalSec': 2,
    'askBeforeStartingCamera': false,
    'letFamilyWatch': true,
    'morseSpeed': 'slow',
  };

  late final Stream<Map<String, dynamic>?> _profile = DashboardData.profileOf(widget.uid);
  final _name = TextEditingController();
  bool _nameLoaded = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  DocumentReference<Map<String, dynamic>> get _doc => DashboardData.profile(widget.uid);

  /// Saves one setting, e.g. ('speed', 'fast') -> users/{uid}.settings.speed = "fast".
  /// Only that key changes: the others stay as the phone saved them.
  Future<void> _save(String key, Object value) async {
    final changes = <String, Object>{'settings.$key': value};
    // The phone also keeps "vibration" = (receive by vibration or both).
    if (key == 'receiveBy') changes['settings.vibration'] = value != 'voice';
    try {
      await _doc.update(changes);
      _toast('Saved. The phone uses it the next time the app opens.');
    } catch (e) {
      _toast('Not saved: $e', error: true);
    }
  }

  Future<void> _saveName() async {
    try {
      await _doc.update({'name': _name.text.trim()});
      _toast('Name saved.');
    } catch (e) {
      _toast('Not saved: $e', error: true);
    }
  }

  void _toast(String text, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(text),
        backgroundColor: error ? AppColors.red : AppColors.navy,
        duration: const Duration(seconds: 3),
      ));
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<Map<String, dynamic>?>(
      stream: _profile,
      builder: (context, snap) {
        if (snap.hasError) {
          return Center(child: Text('Could not read the settings (${snap.error}).'));
        }
        if (!snap.hasData) return const Center(child: CircularProgressIndicator(color: AppColors.teal));

        final profile = snap.data ?? const <String, dynamic>{};
        final saved = (profile['settings'] as Map<String, dynamic>?) ?? const <String, dynamic>{};
        Object get(String key) => saved[key] ?? _defaults[key]!;

        if (!_nameLoaded) {
          _name.text = (profile['name'] as String?) ?? WebAuth.currentUser?.displayName ?? '';
          _nameLoaded = true;
        }

        return ListView(
          padding: const EdgeInsets.all(32),
          children: [
            Semantics(header: true, child: Text('Settings', style: AppText.wPageTitle.copyWith(color: AppColors.navy))),
            const SizedBox(height: 4),
            Text('Changes are saved at once and reach the phone the next time the app opens.',
                style: AppText.wBody.copyWith(color: AppColors.muted)),
            const SizedBox(height: 24),

            // ------------------------------------------------ Profile
            _section('Profile', null, [
              Wrap(
                spacing: 16,
                runSpacing: 16,
                crossAxisAlignment: WrapCrossAlignment.end,
                children: [
                  _field('Name', TextField(controller: _name, decoration: const InputDecoration(hintText: 'Your name'))),
                  _field(
                    'Email',
                    TextField(
                      controller: TextEditingController(text: (profile['email'] as String?) ?? WebAuth.currentUser?.email),
                      enabled: false, // the sign-in email cannot be changed here
                    ),
                  ),
                  SizedBox(
                    height: 52,
                    child: TextButton(
                      onPressed: _saveName,
                      style: TextButton.styleFrom(
                        backgroundColor: AppColors.navy,
                        foregroundColor: AppColors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      child: const Text('Save profile'),
                    ),
                  ),
                ],
              ),
            ]),

            // ------------------------------------------------ Phone app preferences
            _section('Phone app preferences', null, [
              _choice('Language', 'language', get('language'), const {'en': 'English', 'ar': 'Arabic', 'fr': 'French'}),
              _choice('Speaking speed', 'speed', get('speed'), const {'slow': 'Slow', 'normal': 'Normal', 'fast': 'Fast'}),
              _choice('To ask a question', 'askMode', get('askMode'), const {
                'doubleTap': 'Double-tap the screen',
                'holdButton': 'Hold the big button',
                'volumeButton': 'Press a volume button',
              }),
              _choice('Describe automatically', 'intervalSec', get('intervalSec'),
                  const {0: 'Off', 2: 'Every 2 s', 3: 'Every 3 s', 5: 'Every 5 s'}),
              _choice('How much to say', 'detail', get('detail'), const {'short': 'Short', 'detailed': 'Detailed'}),
              _switch('Obstacle alerts', 'Warns about stairs, walls and objects in the way', 'alerts', get('alerts')),
              _switch('Vibration', 'Short buzzes with alerts and taps', 'haptics', get('haptics')),
              _switch('Ask before starting the camera', 'Confirm each time the app opens', 'askBeforeStartingCamera',
                  get('askBeforeStartingCamera')),
            ]),

            // ------------------------------------------------ Vibration mode
            _section(
              'Vibration mode',
              'For users who cannot hear. The phone spells words letter by letter with vibrations (Morse code). '
                  'Setting it here is the easiest way to set it up for someone.',
              [
                _choice('Receive information by', 'receiveBy', get('receiveBy'),
                    const {'voice': 'Voice', 'vibration': 'Vibration', 'both': 'Both'}),
                _choice('Morse speed', 'morseSpeed', get('morseSpeed'),
                    const {'slow': 'Slow', 'normal': 'Normal', 'fast': 'Fast'}),
              ],
            ),

            // ------------------------------------------------ Live watching
            _section(
              'Live watching',
              'Family can watch a session while the phone is in use. The phone always says who started watching. '
                  '(Inviting family comes in step 6.5.)',
              [
                _switch('Allow family to watch live', 'You can turn it off at any time', 'letFamilyWatch',
                    get('letFamilyWatch')),
              ],
            ),
          ],
        );
      },
    );
  }

  // ------------------------------------------------------------ building blocks

  Widget _section(String title, String? hint, List<Widget> children) {
    return Container(
      margin: const EdgeInsets.only(bottom: 20),
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: AppColors.white,
        border: Border.all(color: AppColors.hairline),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(header: true, child: Text(title, style: AppText.wSection.copyWith(color: AppColors.navy))),
          if (hint != null) ...[
            const SizedBox(height: 4),
            Text(hint, style: AppText.wSmall.copyWith(color: AppColors.muted, height: 1.5)),
          ],
          const SizedBox(height: 16),
          for (final child in children) Padding(padding: const EdgeInsets.only(bottom: 16), child: child),
        ],
      ),
    );
  }

  Widget _field(String label, Widget input) {
    return SizedBox(
      width: 320,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: AppText.wBody.copyWith(color: AppColors.navy, fontWeight: FontWeight.w700, fontSize: 15)),
          const SizedBox(height: 8),
          input,
        ],
      ),
    );
  }

  /// One choice among a few (design: a row of buttons, the chosen one in navy).
  Widget _choice<T extends Object>(String title, String key, Object current, Map<T, String> options) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: AppText.wBody.copyWith(color: AppColors.navy, fontWeight: FontWeight.w700, fontSize: 15)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final entry in options.entries)
              Semantics(
                selected: entry.key == current,
                button: true,
                label: '$title, ${entry.value}',
                excludeSemantics: true,
                child: SizedBox(
                  height: 44,
                  child: TextButton(
                    onPressed: entry.key == current ? null : () => _save(key, entry.key),
                    style: TextButton.styleFrom(
                      backgroundColor: entry.key == current ? AppColors.navy : AppColors.white,
                      foregroundColor: AppColors.charcoal,
                      disabledForegroundColor: AppColors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: BorderSide(color: entry.key == current ? AppColors.navy : AppColors.border),
                      ),
                    ),
                    child: Text(
                      entry.value,
                      style: AppText.wBody.copyWith(
                        fontSize: 15,
                        fontWeight: entry.key == current ? FontWeight.w700 : FontWeight.w400,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _switch(String title, String hint, String key, Object current) {
    final on = current == true;
    return MergeSemantics(
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: AppText.wBody.copyWith(color: AppColors.navy, fontWeight: FontWeight.w700, fontSize: 15)),
                Text(hint, style: AppText.wSmall.copyWith(color: AppColors.muted)),
              ],
            ),
          ),
          Switch(
            value: on,
            activeTrackColor: AppColors.teal,
            onChanged: (v) => _save(key, v),
          ),
        ],
      ),
    );
  }
}
