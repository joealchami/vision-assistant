import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../services/dashboard_data.dart';
import '../theme/app_colors.dart';
import '../theme/app_text.dart';
import '../widgets/format.dart';

/// Stats (step 6.9): how the app is used, from the sessions and their history
/// (events, step 6.8). Works for the owner and for family (read only).
///
/// Totals and the per-day chart come from the sessions. Objects, alerts,
/// questions and AI speed come from the events of the most recent sessions
/// in the chosen range (at most [_maxSessionsRead], so the page stays fast).
class StatsPage extends StatefulWidget {
  const StatsPage({super.key, required this.uid, required this.name, required this.sessions, required this.loading});

  final String uid;
  final String name;
  final List<SessionInfo> sessions; // newest first
  final bool loading;

  @override
  State<StatsPage> createState() => _StatsPageState();
}

class _StatsPageState extends State<StatsPage> {
  static const _maxSessionsRead = 30;

  DateRange _range = DateRange.week;
  String? _eventsKey; // which sessions the events below belong to
  Future<List<SessionEvent>>? _events;

  /// Reads the events again only when the list of sessions really changed
  /// (the phone updates lastAt every 30 s, that alone must not reload).
  Future<List<SessionEvent>> _eventsFor(List<SessionInfo> sessions, {bool force = false}) {
    final ids = [for (final s in sessions.take(_maxSessionsRead)) s.id];
    final key = ids.join(',');
    if (force || key != _eventsKey || _events == null) {
      _eventsKey = key;
      _events = DashboardData.eventsOfSessions(widget.uid, ids);
    }
    return _events!;
  }

  @override
  Widget build(BuildContext context) {
    if (widget.loading) return const Center(child: CircularProgressIndicator(color: AppColors.teal));

    final inRange = widget.sessions.where(_range.contains).toList();
    final events = _eventsFor(inRange);

    return ListView(
      padding: const EdgeInsets.all(32),
      children: [
        _header(),
        const SizedBox(height: 24),
        if (inRange.isEmpty)
          _note(widget.sessions.isEmpty
              ? 'No sessions yet. Open the camera in the phone app to start one.'
              : 'No session in this range. Choose a longer range above.')
        else
          FutureBuilder<List<SessionEvent>>(
            future: events,
            builder: (context, snap) {
              final list = snap.data ?? const <SessionEvent>[];
              final loadingEvents = snap.connectionState != ConnectionState.done;
              return LayoutBuilder(builder: (context, box) {
                final wide = box.maxWidth >= 900;
                final half = wide ? (box.maxWidth - 20) / 2 : box.maxWidth;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _cards(inRange, list, loadingEvents, box.maxWidth),
                    const SizedBox(height: 20),
                    _card('Activity per day', _perDay(inRange)),
                    const SizedBox(height: 20),
                    if (snap.hasError)
                      _note('Could not read the history: ${snap.error}')
                    else if (loadingEvents)
                      const Padding(
                        padding: EdgeInsets.all(24),
                        child: Center(child: CircularProgressIndicator(color: AppColors.teal)),
                      )
                    else
                      Wrap(
                        spacing: 20,
                        runSpacing: 20,
                        children: [
                          SizedBox(width: half, child: _card('What the camera saw most', _objects(list))),
                          SizedBox(width: half, child: _card('Alerts', _alerts(list))),
                          SizedBox(width: half, child: _card('Latest questions', _questions(list))),
                          SizedBox(width: half, child: _card('When the app is used', _whenUsed(inRange))),
                        ],
                      ),
                    if (inRange.length > _maxSessionsRead) ...[
                      const SizedBox(height: 12),
                      Text(
                        'Objects, alerts, questions and AI speed are from the $_maxSessionsRead most recent '
                        'sessions of this range.',
                        style: AppText.wSmall.copyWith(color: AppColors.muted),
                      ),
                    ],
                  ],
                );
              });
            },
          ),
      ],
    );
  }

  // ---------------------------------------------------------------- header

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
            Semantics(header: true, child: Text('Stats', style: AppText.wPageTitle.copyWith(color: AppColors.navy))),
            const SizedBox(height: 4),
            Text('How ${widget.name} uses the app', style: AppText.wBody.copyWith(color: AppColors.muted)),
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
                  items: [for (final r in DateRange.values) DropdownMenuItem(value: r, child: Text(r.label))],
                  onChanged: (r) => setState(() => _range = r ?? _range),
                ),
              ),
            ),
            const SizedBox(width: 6),
            IconButton(
              tooltip: 'Refresh',
              onPressed: () => setState(() {
                _eventsFor(widget.sessions.where(_range.contains).toList(), force: true);
              }),
              icon: const Icon(Icons.refresh, color: AppColors.navy),
            ),
          ],
        ),
      ],
    );
  }

  // ---------------------------------------------------------------- the 4 cards

  Widget _cards(List<SessionInfo> sessions, List<SessionEvent> events, bool loadingEvents, double width) {
    var total = Duration.zero;
    for (final s in sessions) {
      total += s.length;
    }
    final average = Duration(seconds: (total.inSeconds / sessions.length).round());

    final timed = [for (final e in events) if (e.serverMs != null && e.isDescription) e.serverMs!];
    final aiSpeed = loadingEvents
        ? '…'
        : timed.isEmpty
            ? '–'
            : '${(timed.reduce((a, b) => a + b) / timed.length / 1000).toStringAsFixed(1)} s';

    final cards = [
      _number('Time with the camera', Format.length(total), Icons.schedule),
      _number('Sessions', '${sessions.length}', Icons.history),
      _number('Average session', Format.length(average), Icons.timelapse),
      _number('AI answer time', aiSpeed, Icons.bolt, hint: 'Average for one photo'),
    ];
    final perRow = width >= 1000 ? 4 : (width >= 560 ? 2 : 1);
    final cardWidth = (width - 16 * (perRow - 1)) / perRow;
    return Wrap(
      spacing: 16,
      runSpacing: 16,
      children: [for (final c in cards) SizedBox(width: cardWidth, child: c)],
    );
  }

  Widget _number(String label, String value, IconData icon, {String? hint}) {
    return Semantics(
      label: '$label: $value',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: AppColors.white,
          border: Border.all(color: AppColors.hairline),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(color: AppColors.tealTint, borderRadius: BorderRadius.circular(12)),
              child: Icon(icon, color: AppColors.tealDark),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: AppText.wSmall.copyWith(color: AppColors.muted)),
                  Text(value,
                      style: AppText.wSection.copyWith(color: AppColors.navy, fontWeight: FontWeight.w800)),
                  if (hint != null) Text(hint, style: AppText.wSmall.copyWith(color: AppColors.muted, fontSize: 12)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------- per day

  /// One bar per day: descriptions (teal), questions (navy), alerts (red).
  Widget _perDay(List<SessionInfo> sessions) {
    final days = _range.days == 0 ? 30 : _range.days;
    final today = DateTime.now();
    final first = DateTime(today.year, today.month, today.day).subtract(Duration(days: days - 1));
    final d = List.filled(days, 0), q = List.filled(days, 0), a = List.filled(days, 0);
    for (final s in sessions) {
      final start = s.startedAt;
      if (start == null) continue;
      final i = DateTime(start.year, start.month, start.day).difference(first).inDays;
      if (i < 0 || i >= days) continue;
      d[i] += s.descriptions;
      q[i] += s.questions;
      a[i] += s.alerts;
    }
    final top = math.max(1, [for (var i = 0; i < days; i++) d[i] + q[i] + a[i]].reduce(math.max));
    const chartHeight = 170.0;

    Widget part(int n, Color color) =>
        n == 0 ? const SizedBox.shrink() : Container(height: chartHeight * n / top, color: color);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(spacing: 16, children: [
          _legend(AppColors.teal, 'Descriptions'),
          _legend(AppColors.navy, 'Questions'),
          _legend(AppColors.red, 'Alerts'),
        ]),
        const SizedBox(height: 14),
        SizedBox(
          height: chartHeight + 26,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (var i = 0; i < days; i++)
                Expanded(
                  child: Tooltip(
                    message: '${Format.day(first.add(Duration(days: i)))}: '
                        '${d[i]} descriptions, ${q[i]} questions, ${a[i]} alerts',
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: days > 14 ? 2 : 6),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          ClipRRect(
                            borderRadius: const BorderRadius.vertical(top: Radius.circular(5)),
                            child: Column(mainAxisSize: MainAxisSize.min, children: [
                              part(a[i], AppColors.red),
                              part(q[i], AppColors.navy),
                              part(d[i], AppColors.teal),
                            ]),
                          ),
                          if (d[i] + q[i] + a[i] == 0) Container(height: 2, color: AppColors.hairline),
                          const SizedBox(height: 6),
                          SizedBox(
                            height: 18,
                            child: (days <= 14 || i % 5 == 0 || i == days - 1)
                                ? FittedBox(
                                    child: Text(_shortDay(first.add(Duration(days: i))),
                                        style: AppText.wSmall.copyWith(color: AppColors.muted, fontSize: 12)),
                                  )
                                : null,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  static String _shortDay(DateTime t) {
    const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    return '${days[t.weekday - 1]} ${t.day}';
  }

  Widget _legend(Color color, String label) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(width: 12, height: 12, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3))),
          const SizedBox(width: 6),
          Text(label, style: AppText.wSmall.copyWith(color: AppColors.charcoal)),
        ],
      );

  // ---------------------------------------------------------------- objects

  Widget _objects(List<SessionEvent> events) {
    final seen = <String, int>{};
    final danger = <String, int>{};
    for (final e in events) {
      // Each object counted once per event (not once per box).
      final names = <String>{for (final o in e.objects) '${o['name'] ?? ''}'}..remove('');
      for (final n in names) {
        seen[n] = (seen[n] ?? 0) + 1;
      }
      for (final o in e.objects) {
        if (o['hazard'] == true && o['name'] != null) danger['${o['name']}'] = (danger['${o['name']}'] ?? 0) + 1;
      }
    }
    if (seen.isEmpty) return _empty('No objects saved yet.');
    final top = seen.entries.toList()..sort((x, y) => y.value.compareTo(x.value));
    final best = top.first.value;
    return Column(
      children: [
        for (final e in top.take(8))
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Semantics(
              label: '${e.key}: ${e.value} times${danger[e.key] != null ? ', ${danger[e.key]} times a danger' : ''}',
              excludeSemantics: true,
              child: Row(
                children: [
                  SizedBox(
                    width: 110,
                    child: Text(_capital(e.key),
                        overflow: TextOverflow.ellipsis,
                        style: AppText.wBody.copyWith(color: AppColors.charcoal, fontSize: 15)),
                  ),
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, box) => Align(
                        alignment: Alignment.centerLeft,
                        child: Container(
                          height: 14,
                          width: math.max(4, box.maxWidth * e.value / best),
                          decoration: BoxDecoration(
                            color: danger[e.key] != null ? AppColors.red : AppColors.teal,
                            borderRadius: BorderRadius.circular(7),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  SizedBox(
                    width: 36,
                    child: Text('${e.value}',
                        textAlign: TextAlign.right,
                        style: AppText.wBody.copyWith(color: AppColors.navy, fontWeight: FontWeight.w700, fontSize: 15)),
                  ),
                ],
              ),
            ),
          ),
        if (danger.isNotEmpty)
          Align(
            alignment: Alignment.centerLeft,
            child: Text('Red = was a danger at least once', style: AppText.wSmall.copyWith(color: AppColors.muted)),
          ),
      ],
    );
  }

  // ---------------------------------------------------------------- alerts

  Widget _alerts(List<SessionEvent> events) {
    final alerts = events.where((e) => e.isAlert).toList();
    if (alerts.isEmpty) return _empty('No alerts. The way was clear.');
    final stop = alerts.where((e) => e.alertLevel == 'stop').length;
    final careful = alerts.length - stop;

    final cause = <String, int>{};
    for (final e in alerts) {
      for (final o in e.objects.where((o) => o['hazard'] == true)) {
        final n = '${o['name'] ?? ''}';
        if (n.isNotEmpty) cause[n] = (cause[n] ?? 0) + 1;
      }
    }
    final causes = cause.entries.toList()..sort((x, y) => y.value.compareTo(x.value));
    alerts.sort((x, y) => (y.time ?? DateTime(2000)).compareTo(x.time ?? DateTime(2000)));
    final last = alerts.first;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: _bigCount('Stop', stop, AppColors.red, AppColors.redTint)),
            const SizedBox(width: 12),
            Expanded(child: _bigCount('Careful', careful, AppColors.navy, AppColors.sunTint)),
          ],
        ),
        if (causes.isNotEmpty) ...[
          const SizedBox(height: 14),
          Text('Most alerts came from', style: AppText.wSmall.copyWith(color: AppColors.muted)),
          const SizedBox(height: 4),
          Text(causes.take(3).map((c) => '${_capital(c.key)} (${c.value})').join(' · '),
              style: AppText.wBody.copyWith(color: AppColors.charcoal)),
        ],
        const SizedBox(height: 14),
        Text('Last alert · ${Format.dayTime(last.time)}', style: AppText.wSmall.copyWith(color: AppColors.muted)),
        const SizedBox(height: 4),
        Text(last.text, style: AppText.wBody.copyWith(color: AppColors.charcoal)),
      ],
    );
  }

  Widget _bigCount(String label, int n, Color color, Color tint) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: tint, borderRadius: BorderRadius.circular(14)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('$n', style: AppText.wPageTitle.copyWith(color: color)),
            Text(label, style: AppText.wSmall.copyWith(color: color, fontWeight: FontWeight.w700)),
          ],
        ),
      );

  // ---------------------------------------------------------------- questions

  Widget _questions(List<SessionEvent> events) {
    final questions = events.where((e) => e.isQuestion).toList()
      ..sort((x, y) => (y.time ?? DateTime(2000)).compareTo(x.time ?? DateTime(2000)));
    if (questions.isEmpty) return _empty('No questions asked yet.');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final e in questions.take(6))
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: MergeSemantics(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(Format.dayTime(e.time), style: AppText.wSmall.copyWith(color: AppColors.muted, fontSize: 13)),
                  Text('“${e.question ?? ''}”',
                      style: AppText.wBody.copyWith(color: AppColors.navy, fontStyle: FontStyle.italic)),
                  Text(e.text, style: AppText.wBody.copyWith(color: AppColors.charcoal, fontSize: 15)),
                ],
              ),
            ),
          ),
        Text('${Format.count(questions.length, 'question', 'questions')} in total',
            style: AppText.wSmall.copyWith(color: AppColors.muted)),
      ],
    );
  }

  // ---------------------------------------------------------------- when

  /// Sessions by part of the day, and the languages used.
  Widget _whenUsed(List<SessionInfo> sessions) {
    const parts = ['Morning', 'Afternoon', 'Evening', 'Night'];
    final count = List.filled(4, 0);
    final languages = <String, int>{};
    for (final s in sessions) {
      final h = s.startedAt?.hour;
      if (h != null) {
        final i = h >= 5 && h < 12 ? 0 : (h >= 12 && h < 17 ? 1 : (h >= 17 && h < 21 ? 2 : 3));
        count[i]++;
      }
      languages[s.language] = (languages[s.language] ?? 0) + 1;
    }
    final best = math.max(1, count.reduce(math.max));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < 4; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Semantics(
              label: '${parts[i]}: ${Format.count(count[i], 'session', 'sessions')}',
              excludeSemantics: true,
              child: Row(
                children: [
                  SizedBox(
                    width: 90,
                    child: Text(parts[i], style: AppText.wBody.copyWith(color: AppColors.charcoal, fontSize: 15)),
                  ),
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, box) => Align(
                        alignment: Alignment.centerLeft,
                        child: Container(
                          height: 14,
                          width: math.max(4, box.maxWidth * count[i] / best),
                          decoration: BoxDecoration(color: AppColors.navy, borderRadius: BorderRadius.circular(7)),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  SizedBox(
                    width: 36,
                    child: Text('${count[i]}',
                        textAlign: TextAlign.right,
                        style: AppText.wBody.copyWith(color: AppColors.navy, fontWeight: FontWeight.w700, fontSize: 15)),
                  ),
                ],
              ),
            ),
          ),
        const SizedBox(height: 6),
        Text('Languages', style: AppText.wSmall.copyWith(color: AppColors.muted)),
        const SizedBox(height: 4),
        Text(
          languages.entries.map((e) => '${Format.language(e.key)} (${e.value})').join(' · '),
          style: AppText.wBody.copyWith(color: AppColors.charcoal),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------- helpers

  Widget _card(String title, Widget child) => Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: AppColors.white,
          border: Border.all(color: AppColors.hairline),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(header: true, child: Text(title, style: AppText.wSection.copyWith(color: AppColors.navy))),
            const SizedBox(height: 14),
            child,
          ],
        ),
      );

  Widget _empty(String text) => Text(text, style: AppText.wBody.copyWith(color: AppColors.muted));

  Widget _note(String text) => Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(color: AppColors.gray100, borderRadius: BorderRadius.circular(18)),
        child: Text(text, style: AppText.wBody.copyWith(color: AppColors.navy)),
      );

  static String _capital(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);
}
