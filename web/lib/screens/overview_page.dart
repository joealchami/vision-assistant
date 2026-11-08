import 'package:flutter/material.dart';

import '../services/dashboard_data.dart';
import '../services/web_auth.dart';
import '../theme/app_colors.dart';
import '../theme/app_icons.dart';
import '../theme/app_text.dart';
import '../widgets/format.dart';

/// Web design "Main" (Overview): live banner, 4 totals, the latest session,
/// and the most recent sessions. Real data from Firestore.
class OverviewPage extends StatefulWidget {
  const OverviewPage({
    super.key,
    required this.uid,
    required this.sessions,
    required this.loading,
    required this.error,
    required this.onOpenSessions,
  });

  final String uid;
  final List<SessionInfo> sessions; // newest first
  final bool loading;
  final Object? error;
  final VoidCallback onOpenSessions;

  @override
  State<OverviewPage> createState() => _OverviewPageState();
}

class _OverviewPageState extends State<OverviewPage> {
  DateRange _range = DateRange.week;

  String get _name {
    final user = WebAuth.currentUser;
    return user?.displayName ?? user?.email ?? 'The user';
  }

  @override
  Widget build(BuildContext context) {
    if (widget.error != null) {
      return _message('Could not read the sessions. Check your internet, then reload the page.\n(${widget.error})');
    }
    if (widget.loading) {
      return const Center(child: CircularProgressIndicator(color: AppColors.teal));
    }

    final inRange = widget.sessions.where(_range.contains).toList();
    final totals = Totals.of(inRange);
    final live = widget.sessions.where((s) => s.isLiveNow).firstOrNull;
    final latest = widget.sessions.firstOrNull;

    return ListView(
      padding: const EdgeInsets.all(32),
      children: [
        _header(),
        const SizedBox(height: 24),
        if (live != null) ...[_liveBanner(live), const SizedBox(height: 24)],
        if (widget.sessions.isEmpty)
          _empty()
        else ...[
          _totals(totals),
          const SizedBox(height: 24),
          if (latest != null) _latest(latest),
          const SizedBox(height: 24),
          _recent(widget.sessions.take(5).toList()),
        ],
      ],
    );
  }

  Widget _header() {
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.end,
      spacing: 16,
      runSpacing: 16,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              header: true,
              child: Text('Overview', style: AppText.wPageTitle.copyWith(color: AppColors.navy)),
            ),
            const SizedBox(height: 4),
            Text("$_name's activity from the phone app",
                style: AppText.wBody.copyWith(color: AppColors.muted)),
          ],
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              height: 44,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: AppColors.white,
                border: Border.all(color: AppColors.border),
                borderRadius: BorderRadius.circular(12),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<DateRange>(
                  value: _range,
                  style: AppText.wBody.copyWith(color: AppColors.charcoal, fontSize: 15),
                  items: [
                    for (final r in DateRange.values) DropdownMenuItem(value: r, child: Text(r.label)),
                  ],
                  onChanged: (r) => setState(() => _range = r ?? _range),
                ),
              ),
            ),
            const SizedBox(width: 10),
            _tealButton('All sessions', widget.onOpenSessions, height: 44),
          ],
        ),
      ],
    );
  }

  Widget _liveBanner(SessionInfo s) {
    final last = s.lastText;
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 18),
        decoration: BoxDecoration(
          color: AppColors.sunTint,
          border: Border.all(color: AppColors.sun, width: 2),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 18,
          runSpacing: 12,
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: const BoxDecoration(color: AppColors.red, shape: BoxShape.circle),
              child: const Center(child: CircleAvatar(radius: 8, backgroundColor: AppColors.white)),
            ),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('LIVE NOW',
                      style: AppText.wSmall.copyWith(color: AppColors.red, fontWeight: FontWeight.w700, letterSpacing: 0.5)),
                  Text('$_name is using the app right now',
                      style: AppText.wSection.copyWith(color: AppColors.navy, fontSize: 21)),
                  Text(
                    'Started ${Format.time(s.startedAt)} · ${Format.length(s.length)}'
                    '${last == null ? '' : ' · Last description: "$last"'}',
                    style: AppText.wSmall.copyWith(color: AppColors.muted, fontSize: 15),
                  ),
                ],
              ),
            ),
            Tooltip(
              message: 'Watching live comes in step 6.5',
              child: _tealButton('Watch live', null, height: 52),
            ),
          ],
        ),
      ),
    );
  }

  Widget _totals(Totals t) {
    return Wrap(
      spacing: 16,
      runSpacing: 16,
      children: [
        _stat('Sessions', t.sessions, 'Times the app was opened'),
        _stat('Descriptions', t.descriptions, 'Snapshots described'),
        _stat('Questions', t.questions, 'Asked by voice'),
        _stat('Alerts', t.alerts, 'Obstacles warned about', danger: true),
      ],
    );
  }

  Widget _stat(String title, int value, String hint, {bool danger = false}) {
    return Semantics(
      label: '$title: $value. $hint',
      excludeSemantics: true,
      child: Container(
        width: 220,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: danger ? AppColors.redTint : AppColors.gray100,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title,
                style: AppText.wSmall.copyWith(
                  color: danger ? AppColors.red : AppColors.muted,
                  fontSize: 15,
                  fontWeight: danger ? FontWeight.w700 : FontWeight.w400,
                )),
            const SizedBox(height: 6),
            Text('$value', style: AppText.wStat.copyWith(color: danger ? AppColors.red : AppColors.navy)),
            const SizedBox(height: 6),
            Text(hint, style: AppText.wSmall.copyWith(color: AppColors.muted)),
          ],
        ),
      ),
    );
  }

  Widget _latest(SessionInfo s) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 22),
      decoration: BoxDecoration(color: AppColors.navy, borderRadius: BorderRadius.circular(20)),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 20,
        runSpacing: 16,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Latest session', style: AppText.wSmall.copyWith(color: AppColors.border)),
              const SizedBox(height: 6),
              Text(Format.span(s.startedAt, s.endedAt),
                  style: AppText.wSection.copyWith(color: AppColors.white, fontSize: 24)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _chip(Format.length(s.length)),
                  _chip(Format.count(s.descriptions, 'description', 'descriptions')),
                  _chip(Format.count(s.questions, 'question', 'questions')),
                  _chip(Format.count(s.alerts, 'alert', 'alerts'), danger: s.alerts > 0),
                  _chip(Format.language(s.language)),
                ],
              ),
            ],
          ),
          _tealButton('All sessions', widget.onOpenSessions, height: 48),
        ],
      ),
    );
  }

  Widget _recent(List<SessionInfo> list) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.white,
        border: Border.all(color: AppColors.hairline),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text('Recent sessions', style: AppText.wSection.copyWith(color: AppColors.navy)),
                ),
              ),
              TextButton(onPressed: widget.onOpenSessions, child: const Text('See all sessions')),
            ],
          ),
          for (final s in list)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
              decoration: const BoxDecoration(border: Border(top: BorderSide(color: AppColors.hairline))),
              child: Row(
                children: [
                  SizedBox(
                    width: 92,
                    child: _badge(
                      s.isLiveNow ? 'Live' : (s.alerts > 0 ? Format.count(s.alerts, 'alert', 'alerts') : 'Session'),
                      danger: s.isLiveNow || s.alerts > 0,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          s.lastText ?? 'No description yet',
                          style: AppText.wBody.copyWith(color: AppColors.navy, fontWeight: FontWeight.w700),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          '${Format.span(s.startedAt, s.endedAt)} · ${Format.length(s.length)} · '
                          '${Format.count(s.descriptions, 'description', 'descriptions')}',
                          style: AppText.wSmall.copyWith(color: AppColors.muted),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _empty() {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(color: AppColors.gray100, borderRadius: BorderRadius.circular(18)),
      child: Row(
        children: [
          const Icon(AppIcons.camera, color: AppColors.navy, size: 32),
          const SizedBox(width: 16),
          Expanded(
            child: Text(
              'No sessions yet. Open the camera in the phone app: each time it opens, a session appears here.',
              style: AppText.wBody.copyWith(color: AppColors.navy),
            ),
          ),
        ],
      ),
    );
  }

  Widget _message(String text) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Text(text, textAlign: TextAlign.center, style: AppText.wBody.copyWith(color: AppColors.red)),
        ),
      );

  Widget _chip(String text, {bool danger = false}) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: danger ? AppColors.red : AppColors.navy700,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(text, style: AppText.wSmall.copyWith(color: AppColors.white)),
      );

  Widget _badge(String text, {bool danger = false}) => Container(
        padding: const EdgeInsets.symmetric(vertical: 4),
        decoration: BoxDecoration(
          color: danger ? AppColors.redTint : AppColors.tealTint,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: AppText.wSmall.copyWith(
            color: danger ? AppColors.red : AppColors.tealDark,
            fontSize: 13,
            fontWeight: FontWeight.w700,
          ),
        ),
      );

  /// [onPressed] null = shown but not usable yet (grey).
  Widget _tealButton(String label, VoidCallback? onPressed, {required double height}) {
    return SizedBox(
      height: height,
      child: TextButton(
        onPressed: onPressed,
        style: TextButton.styleFrom(
          backgroundColor: AppColors.teal,
          foregroundColor: AppColors.white,
          disabledBackgroundColor: AppColors.border,
          disabledForegroundColor: AppColors.navy,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
        child: Text(label, style: AppText.wBody.copyWith(fontWeight: FontWeight.w700)),
      ),
    );
  }
}
