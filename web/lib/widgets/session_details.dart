import 'package:flutter/material.dart';

import '../services/dashboard_data.dart';
import '../theme/app_colors.dart';
import '../theme/app_text.dart';
import 'format.dart';
import 'replay_view.dart';
import 'video_view.dart';

/// What the timeline shows (the buttons above it).
enum _Show { all, alerts, questions, descriptions }

/// "Open" on the Sessions page (step 6.9): the summary of a session and its
/// full timeline, every description, question and alert with its time,
/// exactly as the phone saved it (step 6.8). Updates by itself while live.
class SessionDetails extends StatefulWidget {
  const SessionDetails({super.key, required this.uid, required this.session});

  final String uid; // the account (own or family)
  final SessionInfo session;

  static Future<void> open(BuildContext context, {required String uid, required SessionInfo session}) =>
      showDialog<void>(context: context, builder: (_) => SessionDetails(uid: uid, session: session));

  @override
  State<SessionDetails> createState() => _SessionDetailsState();
}

class _SessionDetailsState extends State<SessionDetails> {
  late final Stream<List<SessionEvent>> _events = DashboardData.eventsOf(widget.uid, widget.session.id);
  late final Stream<SessionInfo> _session = DashboardData.sessionOf(widget.uid, widget.session.id);
  _Show _show = _Show.all;

  /// The session as it is now (updated live while the window is open).
  late SessionInfo s = widget.session;

  bool _keep(SessionEvent e) => switch (_show) {
        _Show.all => true,
        _Show.alerts => e.isAlert,
        _Show.questions => e.isQuestion,
        _Show.descriptions => e.isDescription,
      };

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<SessionInfo>(
      stream: _session,
      builder: (context, snap) {
        if (snap.hasData) s = snap.data!;
        return _window(context);
      },
    );
  }

  Widget _window(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 720, maxHeight: screen.height * 0.88),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 20, 16, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _title(),
              const SizedBox(height: 12),
              _summary(),
              const SizedBox(height: 16),
              Expanded(child: _timeline()),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Close')),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _title() {
    return Row(
      children: [
        Expanded(
          child: Semantics(
            header: true,
            child: Text(Format.span(s.startedAt, s.endedAt),
                style: AppText.wSection.copyWith(color: AppColors.navy)),
          ),
        ),
        if (s.isLiveNow) _pill('LIVE', AppColors.red, AppColors.redTint),
        IconButton(
          tooltip: 'Close',
          onPressed: () => Navigator.of(context).pop(),
          icon: const Icon(Icons.close),
        ),
      ],
    );
  }

  Widget _summary() {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        _fact(Icons.schedule, Format.length(s.length)),
        _fact(Icons.visibility_outlined, Format.count(s.descriptions, 'description', 'descriptions')),
        _fact(Icons.mic_none, Format.count(s.questions, 'question', 'questions')),
        _fact(Icons.warning_amber_rounded, Format.count(s.alerts, 'alert', 'alerts'), danger: s.alerts > 0),
        _fact(Icons.translate, Format.language(s.language)),
        _fact(Icons.phone_android, s.device.isEmpty ? 'Phone' : s.device),
      ],
    );
  }

  Widget _fact(IconData icon, String text, {bool danger = false}) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: danger ? AppColors.redTint : AppColors.gray100,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 18, color: danger ? AppColors.red : AppColors.navy),
            const SizedBox(width: 6),
            Text(text, style: AppText.wSmall.copyWith(color: danger ? AppColors.red : AppColors.navy)),
          ],
        ),
      );

  // ---------------------------------------------------------------- timeline

  Widget _timeline() {
    return StreamBuilder<List<SessionEvent>>(
      stream: _events,
      builder: (context, snap) {
        if (snap.hasError) {
          return _note('Could not read the history of this session.\n(${snap.error})');
        }
        if (!snap.hasData) return const Center(child: CircularProgressIndicator(color: AppColors.teal));
        final all = snap.data!;
        if (all.isEmpty) {
          return _note(s.descriptions + s.questions + s.alerts == 0
              ? 'Nothing was said in this session.'
              : 'This session is older than the history (step 6.8): only the totals above were saved.\n'
                  'Last sentence: ${s.lastText ?? '–'}');
        }
        final shown = all.where(_keep).toList();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _replayButton(all),
                if (s.hasFrames) _videoButton(),
                _choice(_Show.all, 'Everything (${all.length})'),
                _choice(_Show.alerts, 'Alerts (${all.where((e) => e.isAlert).length})'),
                _choice(_Show.questions, 'Questions (${all.where((e) => e.isQuestion).length})'),
                _choice(_Show.descriptions, 'Descriptions (${all.where((e) => e.isDescription).length})'),
              ],
            ),
            const SizedBox(height: 12),
            Expanded(
              child: shown.isEmpty
                  ? _note('Nothing of this kind in this session.')
                  : ListView.builder(
                      itemCount: shown.length,
                      itemBuilder: (context, i) => _EventRow(
                        event: shown[i],
                        isLast: i == shown.length - 1,
                      ),
                    ),
            ),
          ],
        );
      },
    );
  }

  /// Replay the session like watching it live again (step 6.13).
  Widget _replayButton(List<SessionEvent> all) {
    final pictures = all.where((e) => e.image != null).length;
    return TextButton.icon(
      onPressed: () => ReplayView.open(context, events: all, language: s.language),
      icon: const Icon(Icons.play_circle_fill),
      label: Text(pictures == 0 ? 'Replay' : 'Replay ($pictures pictures)'),
      style: TextButton.styleFrom(
        backgroundColor: AppColors.teal,
        foregroundColor: AppColors.white,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }

  /// The session video, if the phone recorded one (step 6.13b).
  Widget _videoButton() => TextButton.icon(
        onPressed: () => VideoView.open(context, uid: widget.uid, session: s),
        icon: const Icon(Icons.movie_outlined),
        label: const Text('Video'),
        style: TextButton.styleFrom(
          backgroundColor: AppColors.navy,
          foregroundColor: AppColors.white,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
      );

  Widget _choice(_Show value, String label) {
    final on = _show == value;
    return Semantics(
      selected: on,
      button: true,
      child: TextButton(
        onPressed: () => setState(() => _show = value),
        style: TextButton.styleFrom(
          backgroundColor: on ? AppColors.navy : AppColors.white,
          foregroundColor: on ? AppColors.white : AppColors.charcoal,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: BorderSide(color: on ? AppColors.navy : AppColors.border),
          ),
        ),
        child: Text(label, style: AppText.wSmall.copyWith(fontWeight: on ? FontWeight.w700 : null)),
      ),
    );
  }

  Widget _note(String text) => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: AppColors.gray100, borderRadius: BorderRadius.circular(14)),
        child: Text(text, style: AppText.wBody.copyWith(color: AppColors.navy)),
      );
}

Widget _pill(String text, Color color, Color background) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(8)),
      child: Text(text, style: AppText.wSmall.copyWith(color: color, fontWeight: FontWeight.w700, fontSize: 13)),
    );

/// One line of the timeline: time, a coloured dot, what was said, the objects.
class _EventRow extends StatelessWidget {
  const _EventRow({required this.event, required this.isLast});

  final SessionEvent event;
  final bool isLast;

  ({Color color, Color tint, IconData icon, String label}) get _look {
    if (event.isAlert) {
      final stop = event.alertLevel == 'stop';
      return (
        color: AppColors.red,
        tint: AppColors.redTint,
        icon: stop ? Icons.do_not_step : Icons.warning_amber_rounded,
        label: stop ? 'Stop' : 'Careful',
      );
    }
    if (event.isQuestion) {
      return (color: AppColors.navy, tint: AppColors.gray100, icon: Icons.mic_none, label: 'Question');
    }
    return (color: AppColors.tealDark, tint: AppColors.tealTint, icon: Icons.visibility_outlined, label: 'Description');
  }

  @override
  Widget build(BuildContext context) {
    final look = _look;
    final time = event.time;
    final seconds = time == null ? '' : ':${time.second.toString().padLeft(2, '0')}';
    return MergeSemantics(
      child: Stack(
        children: [
          // The line that joins the events (under the dot).
          if (!isLast)
            Positioned(
              left: 64 + 16,
              top: 30,
              bottom: 0,
              child: Container(width: 2, color: AppColors.hairline),
            ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 64,
                child: Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text('${Format.time(time)}$seconds',
                      style: AppText.wSmall.copyWith(color: AppColors.muted, fontSize: 13)),
                ),
              ),
              Container(
                width: 34,
                height: 34,
                alignment: Alignment.topCenter,
                child: Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(color: look.tint, shape: BoxShape.circle),
                  child: Icon(look.icon, size: 16, color: look.color),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 18, top: 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(look.label,
                              style: AppText.wSmall.copyWith(color: look.color, fontWeight: FontWeight.w700)),
                          if (event.serverMs != null) ...[
                            const SizedBox(width: 8),
                            Text('· AI ${_seconds(event.serverMs!)}',
                                style: AppText.wSmall.copyWith(color: AppColors.muted, fontSize: 13)),
                          ],
                        ],
                      ),
                      if (event.isQuestion && (event.question ?? '').isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text('“${event.question}”',
                            style: AppText.wBody.copyWith(color: AppColors.navy, fontStyle: FontStyle.italic)),
                      ],
                      const SizedBox(height: 4),
                      SelectableText(event.text, style: AppText.wBody.copyWith(color: AppColors.charcoal)),
                      if (event.objects.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [for (final o in event.objects) _objectChip(o)],
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// "door · right · 3 m", red if it is a danger.
  Widget _objectChip(Map<String, dynamic> o) {
    final hazard = o['hazard'] == true;
    final parts = <String>[
      '${o['name'] ?? '?'}',
      if (o['position'] != null) '${o['position']}',
      if (o['distance_m'] is num) Format.meters(o['distance_m'] as num),
    ];
    return _pill(parts.join(' · '), hazard ? AppColors.red : AppColors.navy,
        hazard ? AppColors.redTint : AppColors.gray100);
  }

  static String _seconds(int ms) => ms < 1000 ? '$ms ms' : '${(ms / 1000).toStringAsFixed(1)} s';
}
