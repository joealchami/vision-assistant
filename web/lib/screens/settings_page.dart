import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../services/dashboard_data.dart';
import '../services/family_service.dart';
import '../services/web_auth.dart';
import '../theme/app_colors.dart';
import '../theme/app_text.dart';
import '../widgets/my_data_section.dart';

/// Web design "Settings": change the phone app's preferences from the computer
/// (easier for a helper setting it up for someone).
///
/// Every change is saved at once in users/{uid}.settings, with the SAME keys
/// and values as the phone (app_settings.dart -> toMap). The phone reads them
/// when the app opens.
///
/// Family access (step 6.5a): invite people by email, see who can view, remove them.
/// Your data (step 6.11): download everything, delete the history or the account.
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
    'serverUrl': '',
    'keepPictures': false,
    'recordVideo': false,
    'voiceControl': true,
  };

  late final Stream<Map<String, dynamic>?> _profile = DashboardData.profileOf(widget.uid);
  final _name = TextEditingController();
  bool _nameLoaded = false;
  final _server = TextEditingController(); // step 6.10: the AI server address for a real phone

  @override
  void dispose() {
    _name.dispose();
    _server.dispose();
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

  /// Same rule as the phone (config.dart normalizeServer):
  /// "192.168.1.25" -> "http://192.168.1.25:8000". '' if it is not an address.
  static String _normalizeServer(String input) {
    var text = input.trim();
    if (text.isEmpty) return '';
    if (!text.startsWith('http://') && !text.startsWith('https://')) text = 'http://$text';
    final uri = Uri.tryParse(text);
    if (uri == null || uri.host.isEmpty) return '';
    if (uri.hasPort) return '${uri.scheme}://${uri.host}:${uri.port}';
    return uri.scheme == 'http' ? 'http://${uri.host}:8000' : 'https://${uri.host}';
  }

  Future<void> _saveServer({bool clear = false}) async {
    final typed = clear ? '' : _server.text.trim();
    final address = _normalizeServer(typed);
    if (typed.isNotEmpty && address.isEmpty) {
      _toast('This is not an address. Example: 192.168.1.25', error: true);
      return;
    }
    _server.text = address;
    await _save('serverUrl', address);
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
          _server.text = (get('serverUrl') as String?) ?? '';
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

            // ------------------------------------------------ Family access
            _section(
              'Family access',
              'People you invite can see your sessions and statistics. They cannot change settings or delete anything.',
              [_FamilyAccess(uid: widget.uid, ownerName: _name.text.trim().isEmpty ? 'Someone' : _name.text.trim(), toast: _toast)],
            ),

            // ------------------------------------------------ Your data (step 6.11)
            _section(
              'Your data',
              'Download a copy of everything saved about you, or delete it.',
              [MyDataSection(uid: widget.uid, toast: _toast)],
            ),

            // ------------------------------------------------ AI server (step 6.10)
            _section(
              'AI server (setup)',
              'Only for a real phone: the address of the laptop running the AI server, on the same Wi-Fi or '
                  'hotspot as the phone (on Windows: ipconfig -> IPv4 Address). Leave empty for the emulator. '
                  'Then close and open the app on the phone.',
              [
                Wrap(
                  spacing: 16,
                  runSpacing: 16,
                  crossAxisAlignment: WrapCrossAlignment.end,
                  children: [
                    _field(
                      'Server address',
                      TextField(
                        controller: _server,
                        decoration: const InputDecoration(hintText: '192.168.1.25 (empty = emulator)'),
                        onSubmitted: (_) => _saveServer(),
                      ),
                    ),
                    SizedBox(
                      height: 52,
                      child: TextButton(
                        onPressed: _saveServer,
                        style: TextButton.styleFrom(
                          backgroundColor: AppColors.navy,
                          foregroundColor: AppColors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 20),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        child: const Text('Save address'),
                      ),
                    ),
                    SizedBox(
                      height: 52,
                      child: TextButton(
                        onPressed: () => _saveServer(clear: true),
                        child: const Text('Use the emulator'),
                      ),
                    ),
                  ],
                ),
              ],
            ),

            // ------------------------------------------------ Live watching
            _section(
              'Live watching',
              'Family can watch a session while the phone is in use. The phone always says who started watching.',
              [
                _switch('Allow family to watch live', 'You can turn it off at any time', 'letFamilyWatch',
                    get('letFamilyWatch')),
                _switch(
                  'Voice control',
                  'Talk to the phone app without pressing anything: "repeat", "speak Arabic", "where is the door?"',
                  'voiceControl',
                  get('voiceControl'),
                ),
                _switch(
                  'Keep pictures for replay',
                  'One small picture per description, so Sessions -> Replay shows what the camera saw. '
                      'Deleted after 7 days. Off: no picture is ever kept.',
                  'keepPictures',
                  get('keepPictures'),
                ),
                _switch(
                  'Record session video',
                  'A picture of every photo (about every 2 s), played as a video in Sessions -> Video. '
                      'Deleted after 7 days. Uses more data.',
                  'recordVideo',
                  get('recordVideo'),
                ),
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

/// Settings -> Family access: invite by email, pending invites, members.
/// There is no email sending (no server on the free plan): after inviting, tell
/// the person to open the dashboard and sign in with that same email.
class _FamilyAccess extends StatefulWidget {
  const _FamilyAccess({required this.uid, required this.ownerName, required this.toast});

  final String uid;
  final String ownerName;
  final void Function(String text, {bool error}) toast;

  @override
  State<_FamilyAccess> createState() => _FamilyAccessState();
}

class _FamilyAccessState extends State<_FamilyAccess> {
  final _email = TextEditingController();
  late final Stream<List<Invite>> _invites = FamilyService.invitesSentBy(widget.uid);
  late final Stream<List<Access>> _members = FamilyService.membersOf(widget.uid);
  bool _busy = false;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _invite() async {
    setState(() => _busy = true);
    final problem = await FamilyService.invite(email: _email.text, ownerName: widget.ownerName);
    if (!mounted) return;
    setState(() => _busy = false);
    if (problem != null) {
      widget.toast(problem, error: true);
    } else {
      widget.toast('Invite saved. Tell them to open the dashboard and sign in with ${FamilyService.normalize(_email.text)}.');
      _email.clear();
    }
  }

  Future<void> _confirm(String question, Future<void> Function() action) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        content: Text(question),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Keep')),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: TextButton.styleFrom(foregroundColor: AppColors.red),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (ok == true) await action();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 12,
          crossAxisAlignment: WrapCrossAlignment.end,
          children: [
            SizedBox(
              width: 320,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Invite by email',
                      style: AppText.wBody.copyWith(color: AppColors.navy, fontWeight: FontWeight.w700, fontSize: 15)),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _email,
                    keyboardType: TextInputType.emailAddress,
                    decoration: const InputDecoration(hintText: 'family@example.com'),
                    onSubmitted: (_) => _busy ? null : _invite(),
                  ),
                ],
              ),
            ),
            SizedBox(
              height: 52,
              child: TextButton(
                onPressed: _busy ? null : _invite,
                style: TextButton.styleFrom(
                  backgroundColor: AppColors.teal,
                  foregroundColor: AppColors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                child: const Text('Send invite'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        StreamBuilder<List<Access>>(
          stream: _members,
          builder: (context, snap) => Column(
            children: [
              for (final m in snap.data ?? const <Access>[])
                _person(
                  letter: (m.memberName.isNotEmpty ? m.memberName : m.memberEmail).substring(0, 1).toUpperCase(),
                  title: m.memberName.isNotEmpty ? '${m.memberName} (${m.memberEmail})' : m.memberEmail,
                  subtitle: 'Can view sessions and statistics',
                  button: 'Remove',
                  onPressed: () => _confirm(
                    'Remove ${m.memberEmail}? They will no longer see your sessions.',
                    () => FamilyService.removeAccess(m.id),
                  ),
                ),
              if (snap.hasError) Text('Could not read family members (${snap.error}).'),
            ],
          ),
        ),
        StreamBuilder<List<Invite>>(
          stream: _invites,
          builder: (context, snap) => Column(
            children: [
              for (final i in snap.data ?? const <Invite>[])
                _person(
                  letter: '?',
                  title: i.email,
                  subtitle: 'Invite pending: they sign in to the dashboard with this email to accept',
                  button: 'Cancel invite',
                  onPressed: () => _confirm('Cancel the invite for ${i.email}?', () => FamilyService.cancelInvite(i.id)),
                ),
              if (snap.hasError) Text('Could not read invites (${snap.error}).'),
            ],
          ),
        ),
      ],
    );
  }

  Widget _person({
    required String letter,
    required String title,
    required String subtitle,
    required String button,
    required VoidCallback onPressed,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(color: AppColors.gray100, borderRadius: BorderRadius.circular(14)),
      child: Row(
        children: [
          CircleAvatar(
            radius: 20,
            backgroundColor: AppColors.navy,
            child: Text(letter, style: AppText.wBody.copyWith(color: AppColors.white, fontWeight: FontWeight.w700)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: AppText.wBody.copyWith(color: AppColors.navy, fontWeight: FontWeight.w700)),
                Text(subtitle, style: AppText.wSmall.copyWith(color: AppColors.muted)),
              ],
            ),
          ),
          TextButton(
            onPressed: onPressed,
            style: TextButton.styleFrom(foregroundColor: AppColors.red),
            child: Text(button),
          ),
        ],
      ),
    );
  }
}
