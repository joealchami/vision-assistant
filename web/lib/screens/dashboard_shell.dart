import 'dart:async';

import 'package:flutter/material.dart';
import 'package:web/web.dart' as web;

import '../services/dashboard_data.dart';
import '../services/web_auth.dart';
import '../theme/app_colors.dart';
import '../theme/app_icons.dart';
import '../theme/app_text.dart';
import 'live_page.dart';
import 'overview_page.dart';
import 'sessions_page.dart';
import 'settings_page.dart';
import 'stats_page.dart';

/// The pages of the side menu.
enum DashboardPage { overview, live, sessions, stats, settings }

/// Web design "Main": the navy side menu on the left, the page on the right.
/// On a narrow window the menu moves into a drawer (the ☰ button).
///
/// [viewUid] is the account shown: your own, or (step 6.5b) a family member's,
/// in which case it is read-only and the Settings page is hidden.
class DashboardShell extends StatefulWidget {
  const DashboardShell({
    super.key,
    required this.viewUid,
    required this.isOwner,
    required this.fallbackName,
    this.onSwitch,
    this.onVerify,
  });

  final String viewUid;
  final bool isOwner;
  final String fallbackName; // used if the profile has no name
  final VoidCallback? onSwitch; // "Switch account" (null = only one account)
  final VoidCallback? onVerify; // "Verify your email" (null = already verified)

  @override
  State<DashboardShell> createState() => _DashboardShellState();
}

class _DashboardShellState extends State<DashboardShell> {
  DashboardPage _page = DashboardPage.overview;

  /// The account shown (your own, or the one you view as family).
  String get _uid => widget.viewUid;

  /// Opened once: Firestore then sends every change by itself.
  late final Stream<List<SessionInfo>> _sessions = DashboardData.sessionsOf(_uid);
  late final Stream<Map<String, dynamic>?> _profile = DashboardData.profileOf(_uid);

  /// The name to show: the one saved in Settings (profile "name"),
  /// else the Google name, else the email.
  /// Step 6.18: the frame search page is served by the AI server (memory database):
  /// <AI server address>/memory. Empty address = the server on this laptop.
  static String _searchUrl(Map<String, dynamic>? profile) {
    var text = ((profile?['settings'] as Map<String, dynamic>?)?['serverUrl'] as String? ?? '').trim();
    if (text.isEmpty) return 'http://localhost:8000/memory';
    if (!text.startsWith('http://') && !text.startsWith('https://')) text = 'http://$text';
    final uri = Uri.tryParse(text);
    if (uri == null || uri.host.isEmpty) return 'http://localhost:8000/memory';
    final port = uri.hasPort ? uri.port : (uri.scheme == 'http' ? 8000 : 443);
    return '${uri.scheme}://${uri.host}:$port/memory';
  }

  String _nameFrom(Map<String, dynamic>? profile) {
    final saved = (profile?['name'] as String?)?.trim();
    if (saved != null && saved.isNotEmpty) return saved;
    return widget.fallbackName;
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
        final serverUrl = _searchUrl(profileSnap.data);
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
              onWatchLive: () => _go(DashboardPage.live),
            ),
          DashboardPage.live => LivePage(
              ownerUid: _uid,
              ownerName: name,
              isOwner: widget.isOwner,
              live: sessions.where((s) => s.isLiveNow).firstOrNull,
              allowed: (profileSnap.data?['settings'] as Map<String, dynamic>?)?['letFamilyWatch'] != false,
            ),
          DashboardPage.sessions => SessionsPage(
              uid: _uid,
              sessions: sessions,
              loading: !sessionsSnap.hasData && !sessionsSnap.hasError,
            ),
          DashboardPage.stats => StatsPage(
              uid: _uid,
              name: name,
              sessions: sessions,
              loading: !sessionsSnap.hasData && !sessionsSnap.hasError,
            ),
          // Family never reaches Settings (the menu hides it), but just in case:
          DashboardPage.settings => widget.isOwner ? SettingsPage(uid: _uid) : const SizedBox.shrink(),
        };

        return LayoutBuilder(builder: (context, box) {
          final wide = box.maxWidth >= 900;
          final menu = _Menu(
              name: name,
              isOwner: widget.isOwner,
              onSwitch: widget.onSwitch,
              onVerify: widget.onVerify,
              selected: _page,
              liveNow: liveNow,
              searchUrl: serverUrl,
              onSelect: (p) {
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
  const _Menu({
    required this.name,
    required this.isOwner,
    required this.onSwitch,
    required this.onVerify,
    required this.selected,
    required this.liveNow,
    required this.onSelect,
    required this.searchUrl,
  });

  final String name; // shown in "Viewing account"
  final bool isOwner;
  final VoidCallback? onSwitch;
  final VoidCallback? onVerify;
  final DashboardPage selected;
  final bool liveNow;
  final ValueChanged<DashboardPage> onSelect;
  final String searchUrl; // the AI server's frame search page (step 6.18)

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
            if (liveNow || selected == DashboardPage.live) _liveItem(),
            _item(DashboardPage.sessions, 'Sessions', AppIcons.sessions),
            _item(DashboardPage.stats, 'Stats', Icons.insights_outlined),
            if (isOwner) _item(DashboardPage.settings, 'Settings', AppIcons.settings),
            if (isOwner)
              _serverItem(
                url: searchUrl,
                label: 'Search frames',
                icon: Icons.image_search_outlined,
                tooltip: 'Search the frames the AI server kept ($searchUrl). Works on the same Wi-Fi as the server.',
              ),
            // Step 6.20: the phone's live video (WebRTC), faces blurred by the server.
            if (isOwner)
              _serverItem(
                url: searchUrl.replaceFirst(RegExp(r'/memory$'), '/live'),
                label: 'Live video',
                icon: Icons.videocam_outlined,
                tooltip: 'Watch the phone camera live, faces blurred. Works on the same Wi-Fi as the server.',
              ),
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
                  Text(isOwner ? 'You are the owner' : 'You are family (view only)',
                      style: AppText.wSmall.copyWith(color: AppColors.border, fontSize: 13)),
                  if (onSwitch != null)
                    TextButton(
                      onPressed: onSwitch,
                      style: TextButton.styleFrom(foregroundColor: AppColors.white, padding: EdgeInsets.zero),
                      child: Text('Switch account', style: AppText.wSmall.copyWith(fontWeight: FontWeight.w700)),
                    ),
                ],
              ),
            ),
            if (onVerify != null)
              TextButton(
                onPressed: onVerify,
                style: TextButton.styleFrom(foregroundColor: AppColors.sun, alignment: Alignment.centerLeft),
                child: Text('Invited by family? Verify your email', style: AppText.wSmall.copyWith(fontSize: 14)),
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

  /// A page of the AI server, opened in a new tab: "Search frames" (step 6.18) and
  /// "Live video" (step 6.20). They are on the laptop's server, so they work on the same
  /// Wi-Fi as the server (the https dashboard cannot talk to an http server itself).
  Widget _serverItem({required String url, required String label, required IconData icon, required String tooltip}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Tooltip(
        message: tooltip,
        child: Semantics(
          button: true,
          link: true,
          label: '$label, opens in a new tab',
          excludeSemantics: true,
          onTap: () => web.window.open(url, '_blank'),
          child: Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(12),
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => web.window.open(url, '_blank'),
              child: SizedBox(
                height: 46,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Row(
                    children: [
                      Icon(icon, color: AppColors.border, size: 22),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(label,
                            style: AppText.wBody.copyWith(color: AppColors.border), overflow: TextOverflow.ellipsis),
                      ),
                      const Icon(Icons.open_in_new, color: AppColors.border, size: 16),
                    ],
                  ),
                ),
              ),
            ),
          ),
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

  /// "Live now" shows while the phone is in use; it opens the Live page (step 6.5c).
  Widget _liveItem() {
    final isSelected = selected == DashboardPage.live;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Semantics(
        button: true,
        selected: isSelected,
        child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => onSelect(DashboardPage.live),
        child: Container(
        height: 46,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.red : const Color(0xFF2A2340),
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
      ),
      ),
    );
  }
}
