import 'package:flutter/material.dart';

import '../services/dashboard_data.dart';
import '../services/web_auth.dart';
import '../theme/app_colors.dart';
import '../theme/app_text.dart';
import '../widgets/format.dart';

/// Web design "Live" (step 6.5c): follow a session while the phone is in use.
///
/// What the phone said appears here within a few seconds (Firestore sends every
/// change of the session by itself). There is no video: photos are never stored.
///
/// A family member watching is written in sessions/{id}/watchers/{uid}, so the
/// phone can say who started watching (step 6.5d). It is removed when they leave.
class LivePage extends StatefulWidget {
  const LivePage({
    super.key,
    required this.ownerUid,
    required this.ownerName,
    required this.isOwner,
    required this.live,
    required this.allowed,
  });

  final String ownerUid;
  final String ownerName;
  final bool isOwner;
  final SessionInfo? live; // null = the phone is not in use right now
  final bool allowed; // the owner's "Allow family to watch live"

  @override
  State<LivePage> createState() => _LivePageState();
}

class _Line {
  const _Line(this.time, this.text);
  final DateTime time;
  final String text;
}

class _LivePageState extends State<LivePage> {
  /// Everything said since this page was opened, newest first.
  final List<_Line> _said = [];

  /// The session we told Firestore we are watching (null = none).
  String? _watchingSession;

  bool get _mayWatch => !widget.isOwner && widget.allowed;

  @override
  void initState() {
    super.initState();
    _remember(widget.live?.lastText);
    _updateWatching();
  }

  @override
  void didUpdateWidget(LivePage old) {
    super.didUpdateWidget(old);
    if (widget.live?.id != old.live?.id) _said.clear(); // a new session started
    _remember(widget.live?.lastText);
    _updateWatching();
  }

  @override
  void dispose() {
    _stopWatching();
    super.dispose();
  }

  void _remember(String? text) {
    if (text == null || text.isEmpty) return;
    if (_said.isNotEmpty && _said.first.text == text) return;
    _said.insert(0, _Line(DateTime.now(), text));
    if (_said.length > 50) _said.removeLast();
  }

  /// Watch the live session (family only, if allowed); stop when it ends.
  void _updateWatching() {
    final sessionId = (_mayWatch && widget.live != null) ? widget.live!.id : null;
    if (sessionId == _watchingSession) return;
    _stopWatching();
    final me = WebAuth.currentUser;
    if (sessionId != null && me != null) {
      _watchingSession = sessionId;
      DashboardData.startWatching(
        ownerUid: widget.ownerUid,
        sessionId: sessionId,
        myUid: me.uid,
        myName: me.displayName ?? me.email ?? 'Family',
      ).catchError((Object e) => debugPrint('Vision Assistant web: could not start watching ($e)'));
    }
  }

  void _stopWatching() {
    final sessionId = _watchingSession;
    final me = WebAuth.currentUser;
    _watchingSession = null;
    if (sessionId == null || me == null) return;
    DashboardData.stopWatching(ownerUid: widget.ownerUid, sessionId: sessionId, myUid: me.uid)
        .catchError((Object e) => debugPrint('Vision Assistant web: could not stop watching ($e)'));
  }

  @override
  Widget build(BuildContext context) {
    final live = widget.live;
    return ListView(
      padding: const EdgeInsets.all(32),
      children: [
        Semantics(header: true, child: Text('Live', style: AppText.wPageTitle.copyWith(color: AppColors.navy))),
        const SizedBox(height: 4),
        Text(
          widget.isOwner ? 'Your phone, right now' : 'Following ${widget.ownerName} right now',
          style: AppText.wBody.copyWith(color: AppColors.muted),
        ),
        const SizedBox(height: 24),
        if (!widget.isOwner && !widget.allowed)
          _note('${widget.ownerName} turned off live watching. You can still see past sessions.')
        else if (live == null)
          _note('${widget.isOwner ? 'Your phone is' : '${widget.ownerName} is'} not using the camera right now. '
              'This page updates by itself as soon as the camera opens.')
        else ...[
          _nowCard(live),
          const SizedBox(height: 24),
          _history(),
        ],
      ],
    );
  }

  Widget _nowCard(SessionInfo s) {
    final last = s.lastAt;
    final ago = last == null ? null : DateTime.now().difference(last).inSeconds;
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(color: AppColors.navy, borderRadius: BorderRadius.circular(20)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const CircleAvatar(radius: 6, backgroundColor: Color(0xFFFF6B5E)),
              const SizedBox(width: 10),
              Text('LIVE', style: AppText.wSmall.copyWith(color: AppColors.white, fontWeight: FontWeight.w700)),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Started ${Format.time(s.startedAt)} · ${Format.length(s.length)}'
                  '${ago == null ? '' : ' · last sign of life ${ago}s ago'}',
                  style: AppText.wSmall.copyWith(color: AppColors.border),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Text('The phone just said', style: AppText.wSmall.copyWith(color: AppColors.border)),
          const SizedBox(height: 6),
          // Screen readers read the new sentence by themselves.
          Semantics(
            liveRegion: true,
            child: Text(
              s.lastText ?? 'Nothing yet. The first description comes in a few seconds.',
              style: AppText.wSection.copyWith(color: AppColors.white, fontSize: 26, height: 1.3),
            ),
          ),
          const SizedBox(height: 18),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _chip(Format.count(s.descriptions, 'description', 'descriptions')),
              _chip(Format.count(s.questions, 'question', 'questions')),
              _chip(Format.count(s.alerts, 'alert', 'alerts'), danger: s.alerts > 0),
              _chip(Format.language(s.language)),
            ],
          ),
          if (!widget.isOwner) ...[
            const SizedBox(height: 14),
            Text('${widget.ownerName} hears that you started watching.',
                style: AppText.wSmall.copyWith(color: AppColors.border)),
          ],
        ],
      ),
    );
  }

  Widget _history() {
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
          Semantics(
            header: true,
            child: Text('Said since you opened this page', style: AppText.wSection.copyWith(color: AppColors.navy)),
          ),
          const SizedBox(height: 8),
          if (_said.isEmpty)
            Text('Nothing yet.', style: AppText.wBody.copyWith(color: AppColors.muted))
          else
            for (final line in _said)
              Container(
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: const BoxDecoration(border: Border(top: BorderSide(color: AppColors.hairline))),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 64,
                      child: Text(Format.time(line.time), style: AppText.wSmall.copyWith(color: AppColors.muted)),
                    ),
                    Expanded(child: Text(line.text, style: AppText.wBody.copyWith(color: AppColors.charcoal))),
                  ],
                ),
              ),
          const SizedBox(height: 8),
          Text(
            'The full history of every session comes when the server saves events (step 5.6).',
            style: AppText.wSmall.copyWith(color: AppColors.muted),
          ),
        ],
      ),
    );
  }

  Widget _note(String text) => Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(color: AppColors.gray100, borderRadius: BorderRadius.circular(18)),
        child: Text(text, style: AppText.wBody.copyWith(color: AppColors.navy)),
      );

  Widget _chip(String text, {bool danger = false}) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: danger ? AppColors.red : AppColors.navy700,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(text, style: AppText.wSmall.copyWith(color: AppColors.white)),
      );
}
