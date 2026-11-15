import 'package:flutter/material.dart';

import '../services/family_service.dart';
import '../services/web_auth.dart';
import '../theme/app_colors.dart';
import '../theme/app_text.dart';
import 'dashboard_shell.dart';

/// After sign-in (step 6.5b): whose account to show?
///
///   - No family access and no invite  -> straight to your own dashboard (as before)
///   - Otherwise                       -> "Choose an account": your own, the accounts
///                                        you can view as family, and invites to accept
class AccountGate extends StatefulWidget {
  const AccountGate({super.key});

  @override
  State<AccountGate> createState() => _AccountGateState();
}

class _AccountGateState extends State<AccountGate> {
  final _me = WebAuth.currentUser!;
  late final Stream<List<Access>> _access = FamilyService.accessOf(_me.uid);

  /// Only a verified email can read its invites (security rules), so an
  /// unverified account gets none until it verifies.
  late Stream<List<Invite>> _invites = _invitesStream();
  Stream<List<Invite>> _invitesStream() => WebAuth.isVerified && _me.email != null
      ? FamilyService.invitesFor(_me.email!)
      : Stream.value(const <Invite>[]);

  /// The account chosen in "Choose an account" (null = not chosen yet).
  Access? _viewing;
  bool _viewingOwn = false;

  String get _myName => _me.displayName ?? _me.email ?? 'You';

  void _choose({Access? access}) => setState(() {
        _viewing = access;
        _viewingOwn = access == null;
      });

  void _backToChooser() => setState(() {
        _viewing = null;
        _viewingOwn = false;
      });

  Future<void> _verify() async {
    final sent = await WebAuth.sendVerification();
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Verify your email'),
        content: Text('$sent\n\nFamily invites appear only for a verified email, so nobody can use your email instead of you.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(), child: const Text('Later')),
          TextButton(
            onPressed: () async {
              final ok = await WebAuth.refreshVerified();
              if (!dialogContext.mounted) return;
              Navigator.of(dialogContext).pop();
              if (ok) setState(() => _invites = _invitesStream());
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                content: Text(ok ? 'Email verified. Your invites will show now.' : 'Not verified yet. Click the link in the email first.'),
              ));
            },
            child: const Text('I clicked the link'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Access>>(
      stream: _access,
      builder: (context, accessSnap) => StreamBuilder<List<Invite>>(
        stream: _invites,
        builder: (context, inviteSnap) {
          final access = accessSnap.data ?? const <Access>[];
          final invites = inviteSnap.data ?? const <Invite>[];
          final loading = (!accessSnap.hasData && !accessSnap.hasError) || (!inviteSnap.hasData && !inviteSnap.hasError);
          if (loading) {
            return const Scaffold(body: Center(child: CircularProgressIndicator(color: AppColors.teal)));
          }

          final hasChoice = access.isNotEmpty || invites.isNotEmpty;
          final onVerify = WebAuth.isVerified ? null : _verify;

          // A family account that was removed while being viewed: back to the choice.
          final viewing = _viewing;
          if (viewing != null && !access.any((a) => a.id == viewing.id)) {
            WidgetsBinding.instance.addPostFrameCallback((_) => _backToChooser());
          }

          if (viewing != null) {
            return DashboardShell(
              key: ValueKey('family_${viewing.ownerUid}'),
              viewUid: viewing.ownerUid,
              isOwner: false,
              fallbackName: viewing.ownerName,
              onSwitch: _backToChooser,
            );
          }
          if (_viewingOwn || !hasChoice) {
            return DashboardShell(
              key: ValueKey('own_${_me.uid}'),
              viewUid: _me.uid,
              isOwner: true,
              fallbackName: _myName,
              onSwitch: hasChoice ? _backToChooser : null,
              onVerify: onVerify,
            );
          }
          return _ChooseAccount(
            myName: _myName,
            access: access,
            invites: invites,
            onChoose: _choose,
          );
        },
      ),
    );
  }
}

/// "Choose an account": invites first (Accept / Decline), then the accounts.
class _ChooseAccount extends StatefulWidget {
  const _ChooseAccount({required this.myName, required this.access, required this.invites, required this.onChoose});

  final String myName;
  final List<Access> access;
  final List<Invite> invites;
  final void Function({Access? access}) onChoose;

  @override
  State<_ChooseAccount> createState() => _ChooseAccountState();
}

class _ChooseAccountState extends State<_ChooseAccount> {
  String? _busyId;

  Future<void> _accept(Invite invite) async {
    setState(() => _busyId = invite.id);
    final problem = await FamilyService.accept(invite);
    if (!mounted) return;
    setState(() => _busyId = null);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(problem ?? 'Done. You can now view ${invite.ownerName}\'s sessions.'),
      backgroundColor: problem == null ? AppColors.navy : AppColors.red,
    ));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.gray100,
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Semantics(
                  header: true,
                  child: Text('Choose an account', style: AppText.wPageTitle.copyWith(color: AppColors.navy)),
                ),
                const SizedBox(height: 6),
                Text('You can view your own sessions, or those of family who invited you.',
                    style: AppText.wBody.copyWith(color: AppColors.muted)),
                const SizedBox(height: 24),
                for (final invite in widget.invites) _inviteCard(invite),
                _accountCard(
                  title: widget.myName,
                  subtitle: 'Your own account',
                  onTap: () => widget.onChoose(),
                ),
                for (final a in widget.access)
                  _accountCard(
                    title: a.ownerName,
                    subtitle: 'Family · view only',
                    onTap: () => widget.onChoose(access: a),
                    onLeave: () => FamilyService.removeAccess(a.id),
                  ),
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(onPressed: WebAuth.signOut, child: const Text('Sign out')),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _inviteCard(Invite invite) {
    final busy = _busyId == invite.id;
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.sunTint,
        border: Border.all(color: AppColors.sun, width: 2),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('INVITATION', style: AppText.wSmall.copyWith(color: AppColors.navy, fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text('${invite.ownerName} invited you to view their sessions',
              style: AppText.wSection.copyWith(color: AppColors.navy)),
          const SizedBox(height: 4),
          Text('You will see their sessions and statistics. You cannot change their settings or delete anything.',
              style: AppText.wSmall.copyWith(color: AppColors.muted)),
          const SizedBox(height: 14),
          Wrap(
            spacing: 10,
            children: [
              SizedBox(
                height: 46,
                child: TextButton(
                  onPressed: busy ? null : () => _accept(invite),
                  style: TextButton.styleFrom(
                    backgroundColor: AppColors.teal,
                    foregroundColor: AppColors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  child: Text(busy ? 'Accepting…' : 'Accept'),
                ),
              ),
              SizedBox(
                height: 46,
                child: TextButton(
                  onPressed: busy ? null : () => FamilyService.decline(invite),
                  style: TextButton.styleFrom(foregroundColor: AppColors.red),
                  child: const Text('Decline'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _accountCard({
    required String title,
    required String subtitle,
    required VoidCallback onTap,
    VoidCallback? onLeave,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 22,
                  backgroundColor: AppColors.navy,
                  child: Text(title.isEmpty ? '?' : title.substring(0, 1).toUpperCase(),
                      style: AppText.wBody.copyWith(color: AppColors.white, fontWeight: FontWeight.w700)),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: AppText.wBody.copyWith(color: AppColors.navy, fontWeight: FontWeight.w700)),
                      Text(subtitle, style: AppText.wSmall.copyWith(color: AppColors.muted)),
                    ],
                  ),
                ),
                if (onLeave != null)
                  TextButton(
                    onPressed: onLeave,
                    style: TextButton.styleFrom(foregroundColor: AppColors.red),
                    child: const Text('Leave'),
                  ),
                const Icon(Icons.chevron_right_rounded, color: AppColors.navy),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
