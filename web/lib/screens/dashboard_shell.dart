import 'dart:async';

import 'package:flutter/material.dart';

import '../services/dashboard_data.dart';
import '../services/web_auth.dart';
import '../theme/app_colors.dart';
import '../theme/app_icons.dart';
import '../theme/app_text.dart';
import 'overview_page.dart';
import 'sessions_page.dart';
import 'settings_page.dart';

/// The pages of the side menu.
enum DashboardPage { overview, sessions, settings }

/// Web design "Main": the navy side menu on the left, the page on the right.
/// On a narrow window the menu moves into a drawer (the ☰ button).
class DashboardShell extends StatefulWidget {
  const DashboardShell({super.key});

  @override
  State<DashboardShell> createState() => _DashboardShellState();
}

class _DashboardShellState extends State<DashboardShell> {
  DashboardPage _page = DashboardPage.overview;

  /// For now the dashboard shows the signed-in user's own account.
  /// (Step 6.5: a family member will view someone else's account.)
  String get _uid => WebAuth.currentUser!.uid;

  /// Opened once: Firestore then sends every change by itself.
  late final Stream<List<SessionInfo>> _sessions = DashboardData.sessionsOf(_uid);
  late final Stream<Map<String, dynamic>?> _profile = DashboardData.profileOf(_uid);

  /// The name to show: the one saved in Settings (profile "name"),
  /// else the Google name, else the email.
  static String _nameFrom(Map<String, dynamic>? profile) {
    final saved = (profile?['name'] as String?)?.trim();
    if (saved != null && saved.isNotEmpty) return saved;
    final user = WebAuth.currentUser;
    return user?.displayName ?? user?.email ?? 'The user';
  }

  /// "Live now" depends on the clock (no sign of life for 60 s = not live),
  /// so the page is redrawn every 15 s even if Firestore sends nothing.
  Timer? _clock;

  @override
  void initState() {
    super.initState();
    _clock = Timer.periodic(const Duration(seconds: 15), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _clock?.cancel();
    super.dispose();
  }

  void _go(DashboardPage page) => setState(() => _page = page);

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<Map<String, dynamic>?>(
      stream: _profile,
      builder: (context, profileSnap) => StreamBuilder<List<SessionInfo>>(
      stream: _sessions,
      builder: (context, sessionsSnap) {
        final name = _nameFrom(profileSnap.data);
        final sessions = sessionsSnap.data ?? const <SessionInfo>[];
        final liveNow = sessions.any((s) => s.isLiveNow);

        final page = switch (_page) {
          DashboardPage.overview => OverviewPage(
              uid: _uid,
              name: name,
              sessions: sessions,
              loading: !sessionsSnap.hasData && !sessionsSnap.hasError,
              error: sessionsSnap.error,
              onOpenSessions: () => _go(DashboardPage.sessions),
            ),
          DashboardPage.sessions => SessionsPage(
              sessions: sessions,
              loading: !sessionsSnap.hasData && !sessionsSnap.hasError,
            ),
          DashboardPage.settings => SettingsPage(uid: _uid),
        };

        return LayoutBuilder(builder: (context, box) {
          final wide = box.maxWidth >= 900;
          final menu = _Menu(name: name, selected: _page, liveNow: liveNow, onSelect: (p) {
            _go(p);
            if (!wide) Navigator.of(context).maybePop(); // close the drawer
          });
          if (wide) {
            return Scaffold(
              body: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [SizedBox(width: 260, child: menu), Expanded(child: page)],
              ),
            );
          }
          return Scaffold(
            appBar: AppBar(
              backgroundColor: AppColors.navy,
              foregroundColor: AppColors.white,
              title: Text('Vision Assistant', style: AppText.wSection.copyWith(color: AppColors.white)),
            ),
            drawer: Drawer(width: 280, backgroundColor: AppColors.navy, child: menu),
            body: page,
          );
        });
      },
      ),
    );
  }
}

class _Menu extends StatelessWidget {
  const _Menu({required this.name, required this.selected, required this.liveNow, required this.onSelect});

  final String name; // shown in "Viewing account"
  final DashboardPage selected;
  final bool liveNow;
  final ValueChanged<DashboardPage> onSelect;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.navy,
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 16),
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 22),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(color: AppColors.teal, borderRadius: BorderRadius.circular(12)),
                    child: const Icon(AppIcons.appMark, color: AppColors.white),
                  ),
                  const SizedBox(width: 10),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Vision Assistant',
                          style: AppText.wBody.copyWith(color: AppColors.white, fontWeight: FontWeight.w700, fontSize: 18)),
                      Text('Dashboard', style: AppText.wSmall.copyWith(color: AppColors.border, fontSize: 13)),
                    ],
                  ),
                ],
              ),
            ),
            _item(DashboardPage.overview, 'Overview', Icons.home_outlined),
            if (liveNow) _liveItem(),
            _item(DashboardPage.sessions, 'Sessions', AppIcons.sessions),
            _item(DashboardPage.settings, 'Settings', AppIcons.settings),
            const Spacer(),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: AppColors.navy700, borderRadius: BorderRadius.circular(14)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Viewing account', style: AppText.wSmall.copyWith(color: AppColors.border, fontSize: 13)),
                  Text(
                    name,
                    style: AppText.wBody.copyWith(color: AppColors.white, fontWeight: FontWeight.w700),
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text('You are the owner', style: AppText.wSmall.copyWith(color: AppColors.border, fontSize: 13)),
                ],
              ),
            ),
            const SizedBox(height: 6),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: WebAuth.signOut,
                style: TextButton.styleFrom(foregroundColor: AppColors.border),
                child: Text('Sign out', style: AppText.wBody.copyWith(fontSize: 15)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _item(DashboardPage page, String label, IconData icon) {
    final isSelected = page == selected;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Semantics(
        selected: isSelected,
        button: true,
        child: Material(
          color: isSelected ? AppColors.teal : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => onSelect(page),
            child: SizedBox(
              height: 46,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(
                  children: [
                    Icon(icon, color: isSelected ? AppColors.white : AppColors.border, size: 22),
                    const SizedBox(width: 12),
                    Text(
                      label,
                      style: AppText.wBody.copyWith(
                        color: isSelected ? AppColors.white : AppColors.border,
                        fontWeight: isSelected ? FontWeight.w700 : FontWeight.w400,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// "Live now" only shows while the phone is in use. Watching comes in step 6.5.
  Widget _liveItem() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Container(
        height: 46,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: const Color(0xFF2A2340),
          border: Border.all(color: AppColors.red),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            const SizedBox(
              width: 22,
              child: Center(child: CircleAvatar(radius: 5, backgroundColor: Color(0xFFFF6B5E))),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text('Live now',
                  style: AppText.wBody.copyWith(color: AppColors.white, fontWeight: FontWeight.w700)),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(color: AppColors.red, borderRadius: BorderRadius.circular(8)),
              child: Text('LIVE', style: AppText.wSmall.copyWith(color: AppColors.white, fontSize: 12)),
            ),
          ],
        ),
      ),
    );
  }
}
