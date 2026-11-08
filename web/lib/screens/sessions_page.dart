import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../services/dashboard_data.dart';
import '../theme/app_colors.dart';
import '../theme/app_text.dart';
import '../widgets/format.dart';

/// Web design "Sessions": every time the app was opened, newest first,
/// with search, filters and pages of 10. "Open" shows the details.
///
/// Search looks in the last sentence of each session for now. When the server
/// saves every event (step 5.6), it will search everything that was said.
class SessionsPage extends StatefulWidget {
  const SessionsPage({super.key, required this.sessions, required this.loading});

  final List<SessionInfo> sessions; // newest first, live from Firestore
  final bool loading;

  @override
  State<SessionsPage> createState() => _SessionsPageState();
}

class _SessionsPageState extends State<SessionsPage> {
  static const _perPage = 10;

  final _search = TextEditingController();
  DateTime? _from;
  DateTime? _to;
  String? _language; // null = all
  bool _withAlerts = false;
  bool _withQuestions = false;
  int _page = 0;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  /// Any filter change goes back to page 1.
  void _filter(VoidCallback change) => setState(() {
        change();
        _page = 0;
      });

  List<SessionInfo> get _filtered {
    final words = _search.text.trim().toLowerCase();
    return widget.sessions.where((s) {
      final start = s.startedAt;
      if (_from != null && (start == null || start.isBefore(_from!))) return false;
      // "To" includes the whole day.
      if (_to != null && (start == null || !start.isBefore(_to!.add(const Duration(days: 1))))) return false;
      if (_language != null && s.language != _language) return false;
      if (_withAlerts && s.alerts == 0) return false;
      if (_withQuestions && s.questions == 0) return false;
      if (words.isNotEmpty && !(s.lastText ?? '').toLowerCase().contains(words)) return false;
      return true;
    }).toList();
  }

  bool get _anyFilter =>
      _search.text.isNotEmpty || _from != null || _to != null || _language != null || _withAlerts || _withQuestions;

  void _clearFilters() => _filter(() {
        _search.clear();
        _from = null;
        _to = null;
        _language = null;
        _withAlerts = false;
        _withQuestions = false;
      });

  Future<void> _pickDate({required bool isFrom}) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: (isFrom ? _from : _to) ?? DateTime.now(),
      firstDate: DateTime(2025),
      lastDate: DateTime.now().add(const Duration(days: 1)),
      helpText: isFrom ? 'From date' : 'To date',
    );
    if (picked == null) return;
    _filter(() {
      if (isFrom) {
        _from = picked;
      } else {
        _to = picked;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    if (widget.loading) return const Center(child: CircularProgressIndicator(color: AppColors.teal));

    final list = _filtered;
    final int pages = math.max(1, (list.length / _perPage).ceil());
    final int page = math.min(_page, pages - 1); // e.g. after a filter removed pages
    final shown = list.skip(page * _perPage).take(_perPage).toList();

    return ListView(
      padding: const EdgeInsets.all(32),
      children: [
        Semantics(header: true, child: Text('Sessions', style: AppText.wPageTitle.copyWith(color: AppColors.navy))),
        const SizedBox(height: 4),
        Text('A new session starts each time the camera is opened in the app',
            style: AppText.wBody.copyWith(color: AppColors.muted)),
        const SizedBox(height: 24),
        _filters(),
        const SizedBox(height: 20),
        if (list.isEmpty) _empty() else _table(shown),
        const SizedBox(height: 16),
        if (list.isNotEmpty) _pager(page, pages, list.length),
      ],
    );
  }

  // ---------------------------------------------------------------- filters

  Widget _filters() {
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        SizedBox(
          width: 320,
          height: 48,
          child: TextField(
            controller: _search,
            onChanged: (_) => _filter(() {}),
            decoration: const InputDecoration(
              hintText: 'Search the last sentence, e.g. "door"',
              prefixIcon: Icon(Icons.search),
              contentPadding: EdgeInsets.symmetric(horizontal: 12),
            ),
          ),
        ),
        _outlineButton(_from == null ? 'From date' : 'From ${Format.day(_from)}', () => _pickDate(isFrom: true)),
        _outlineButton(_to == null ? 'To date' : 'To ${Format.day(_to)}', () => _pickDate(isFrom: false)),
        Container(
          height: 48,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: AppColors.white,
            border: Border.all(color: AppColors.border),
            borderRadius: BorderRadius.circular(12),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String?>(
              value: _language,
              style: AppText.wBody.copyWith(color: AppColors.charcoal, fontSize: 15),
              items: [
                const DropdownMenuItem<String?>(value: null, child: Text('All languages')),
                for (final e in Format.languages.entries) DropdownMenuItem<String?>(value: e.key, child: Text(e.value)),
              ],
              onChanged: (v) => _filter(() => _language = v),
            ),
          ),
        ),
        _toggle('With alerts', _withAlerts, () => _filter(() => _withAlerts = !_withAlerts)),
        _toggle('With questions', _withQuestions, () => _filter(() => _withQuestions = !_withQuestions)),
        if (_anyFilter) TextButton(onPressed: _clearFilters, child: const Text('Clear filters')),
      ],
    );
  }

  Widget _outlineButton(String label, VoidCallback onTap) {
    return SizedBox(
      height: 48,
      child: OutlinedButton(
        onPressed: onTap,
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.charcoal,
          side: const BorderSide(color: AppColors.border),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
        child: Text(label, style: AppText.wBody.copyWith(fontSize: 15)),
      ),
    );
  }

  /// A filter that is on or off (design: aria-pressed buttons).
  Widget _toggle(String label, bool on, VoidCallback onTap) {
    return Semantics(
      toggled: on,
      child: SizedBox(
        height: 48,
        child: TextButton(
          onPressed: onTap,
          style: TextButton.styleFrom(
            backgroundColor: on ? AppColors.navy : AppColors.white,
            foregroundColor: on ? AppColors.white : AppColors.charcoal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(color: on ? AppColors.navy : AppColors.border),
            ),
          ),
          child: Text(label, style: AppText.wBody.copyWith(fontSize: 15, fontWeight: on ? FontWeight.w700 : null)),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------- table

  Widget _table(List<SessionInfo> rows) {
    final head = AppText.wSmall.copyWith(color: AppColors.muted, fontWeight: FontWeight.w700);
    final cell = AppText.wBody.copyWith(color: AppColors.charcoal, fontSize: 15);
    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: AppColors.hairline),
        borderRadius: BorderRadius.circular(18),
      ),
      clipBehavior: Clip.antiAlias,
      // A narrow window scrolls the table sideways instead of squeezing it.
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: DataTable(
          headingRowColor: const WidgetStatePropertyAll(AppColors.gray100),
          dataRowMinHeight: 56,
          dataRowMaxHeight: 64,
          columns: [
            for (final title in ['Date', 'Time', 'Length', 'Descriptions', 'Questions', 'Alerts', 'Language', ''])
              DataColumn(label: Text(title, style: head)),
          ],
          rows: [
            for (final s in rows)
              DataRow(cells: [
                DataCell(Text(Format.day(s.startedAt), style: cell.copyWith(fontWeight: FontWeight.w700))),
                DataCell(s.isLiveNow
                    ? Row(children: [
                        Text('${Format.time(s.startedAt)} – now', style: cell),
                        const SizedBox(width: 8),
                        _pill('LIVE', danger: true),
                      ])
                    : Text(s.endedAt == null
                        ? Format.time(s.startedAt)
                        : '${Format.time(s.startedAt)} – ${Format.time(s.endedAt)}', style: cell)),
                DataCell(Text(Format.length(s.length), style: cell)),
                DataCell(Text('${s.descriptions}', style: cell)),
                DataCell(Text('${s.questions}', style: cell)),
                DataCell(s.alerts == 0
                    ? Text('None', style: cell.copyWith(color: AppColors.muted))
                    : _pill(Format.count(s.alerts, 'alert', 'alerts'), danger: true)),
                DataCell(Text(Format.language(s.language), style: cell)),
                DataCell(TextButton(
                  onPressed: () => _openSession(s),
                  child: Text('Open', semanticsLabel: 'Open session ${Format.dayTime(s.startedAt)}'),
                )),
              ]),
          ],
        ),
      ),
    );
  }

  Widget _pill(String text, {bool danger = false}) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
        decoration: BoxDecoration(
          color: danger ? AppColors.redTint : AppColors.tealTint,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(text,
            style: AppText.wSmall.copyWith(
              color: danger ? AppColors.red : AppColors.tealDark,
              fontWeight: FontWeight.w700,
              fontSize: 13,
            )),
      );

  Widget _pager(int page, int pages, int total) {
    final first = page * _perPage + 1;
    final last = math.min(first + _perPage - 1, total);
    return Row(
      children: [
        Expanded(
          child: Text('Showing $first–$last of $total sessions',
              style: AppText.wSmall.copyWith(color: AppColors.muted)),
        ),
        _outlineButtonOrDisabled('Previous', page > 0 ? () => setState(() => _page = page - 1) : null),
        const SizedBox(width: 10),
        _outlineButtonOrDisabled('Next', page < pages - 1 ? () => setState(() => _page = page + 1) : null),
      ],
    );
  }

  Widget _outlineButtonOrDisabled(String label, VoidCallback? onTap) {
    return SizedBox(
      height: 44,
      child: OutlinedButton(
        onPressed: onTap,
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.navy,
          side: const BorderSide(color: AppColors.border),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
        child: Text(label),
      ),
    );
  }

  Widget _empty() {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(color: AppColors.gray100, borderRadius: BorderRadius.circular(18)),
      child: Text(
        widget.sessions.isEmpty
            ? 'No sessions yet. Open the camera in the phone app to start one.'
            : 'No session matches these filters.',
        style: AppText.wBody.copyWith(color: AppColors.navy),
      ),
    );
  }

  // ---------------------------------------------------------------- details

  /// The full timeline of a session needs the server's events (step 5.6).
  /// Until then, "Open" shows everything the phone saved about it.
  void _openSession(SessionInfo s) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(Format.span(s.startedAt, s.endedAt), style: AppText.wSection.copyWith(color: AppColors.navy)),
        content: SizedBox(
          width: 460,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _detail('Status', s.isLiveNow ? 'Live now' : 'Ended'),
              _detail('Length', Format.length(s.length)),
              _detail('Descriptions', '${s.descriptions}'),
              _detail('Questions', '${s.questions}'),
              _detail('Alerts', '${s.alerts}'),
              _detail('Language', Format.language(s.language)),
              _detail('Phone', s.device),
              _detail('Last sentence', s.lastText ?? '–'),
              _detail('Session id', s.id),
              const SizedBox(height: 12),
              Text(
                'The full timeline (every description, question and alert) comes when the server saves events.',
                style: AppText.wSmall.copyWith(color: AppColors.muted),
              ),
            ],
          ),
        ),
        actions: [TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Close'))],
      ),
    );
  }

  Widget _detail(String label, String value) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 130,
              child: Text(label, style: AppText.wSmall.copyWith(color: AppColors.muted)),
            ),
            Expanded(child: SelectableText(value, style: AppText.wBody.copyWith(color: AppColors.charcoal))),
          ],
        ),
      );
}
