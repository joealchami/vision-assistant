import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:web/web.dart' as web;

import '../services/dashboard_data.dart';
import '../theme/app_colors.dart';
import '../theme/app_text.dart';
import 'format.dart';

/// Replay of a recorded session (step 6.13): plays the events in order, at
/// their real rhythm, like watching it live again.
///
/// - The picture with its boxes when it was kept ("Keep pictures for replay"
///   on the phone), otherwise a radar: the objects left / center / right at
///   their distance, as the user was told.
/// - Each sentence is shown and spoken aloud (the browser's voice, in the
///   session's language).
/// - 1x / 2x / 4x, pause / play, a slider to jump. Silences longer than
///   [_maxGap] are shortened, so a replay never waits for nothing.
class ReplayView extends StatefulWidget {
  const ReplayView({super.key, required this.events, required this.language});

  final List<SessionEvent> events; // in order (phoneTime)
  final String language; // "en" | "ar" | "fr"

  static Future<void> open(BuildContext context, {required List<SessionEvent> events, required String language}) =>
      showDialog<void>(
        context: context,
        builder: (_) => ReplayView(events: events, language: language),
      );

  @override
  State<ReplayView> createState() => _ReplayViewState();
}

class _ReplayViewState extends State<ReplayView> {
  static const _maxGap = Duration(seconds: 6);
  static const _tick = Duration(milliseconds: 100);

  late final List<SessionEvent> _events = widget.events.where((e) => e.time != null).toList();
  late final List<Duration> _marks = _buildMarks(); // when each event plays, on the replay clock
  late final Duration _total = _events.isEmpty ? Duration.zero : _marks.last + const Duration(seconds: 4);

  Duration _position = Duration.zero;
  bool _playing = false;
  double _speed = 1;
  bool _sound = true;
  int _spoken = -1; // the last event read aloud
  Timer? _timer;

  List<Duration> _buildMarks() {
    final marks = <Duration>[];
    var clock = Duration.zero;
    for (var i = 0; i < _events.length; i++) {
      if (i > 0) {
        final gap = _events[i].time!.difference(_events[i - 1].time!);
        clock += gap > _maxGap ? _maxGap : (gap.isNegative ? Duration.zero : gap);
      }
      marks.add(clock);
    }
    return marks;
  }

  /// The event on screen: the last one whose time has come.
  int get _index {
    var found = 0;
    for (var i = 0; i < _marks.length; i++) {
      if (_marks[i] <= _position) found = i;
    }
    return found;
  }

  @override
  void initState() {
    super.initState();
    if (_events.isNotEmpty) _play();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _stopVoice();
    super.dispose();
  }

  // ------------------------------------------------------------ playing

  void _play() {
    if (_position >= _total) _position = Duration.zero; // ended: start again
    _timer?.cancel();
    _timer = Timer.periodic(_tick, (_) {
      if (!mounted) return;
      setState(() {
        _position += _tick * _speed;
        if (_position >= _total) {
          _position = _total;
          _pause();
        }
      });
      _speakIfNew();
    });
    setState(() => _playing = true);
    _speakIfNew();
  }

  void _pause() {
    _timer?.cancel();
    _timer = null;
    _playing = false;
    _stopVoice();
  }

  void _jumpTo(Duration position) {
    setState(() => _position = position);
    _spoken = -1; // read the event at the new place
    _stopVoice();
    if (_playing) _speakIfNew();
  }

  void _speakIfNew() {
    final i = _index;
    if (i == _spoken || !_playing) return;
    _spoken = i;
    if (!_sound) return;
    final e = _events[i];
    final text = e.isQuestion && (e.question ?? '').isNotEmpty ? '${e.question}. ${e.text}' : e.text;
    _say(text);
  }

  // ------------------------------------------------------------ voice (browser)

  String get _voiceLanguage => switch (widget.language) {
        'ar' => 'ar-SA',
        'fr' => 'fr-FR',
        _ => 'en-US',
      };

  void _say(String text) {
    try {
      final voice = web.window.speechSynthesis;
      voice.cancel(); // never two sentences on top of each other
      final sentence = web.SpeechSynthesisUtterance(text)
        ..lang = _voiceLanguage
        ..rate = math.min(_speed, 2).toDouble();
      voice.speak(sentence);
    } catch (_) {
      // No voice in this browser: the text is still shown.
    }
  }

  void _stopVoice() {
    try {
      web.window.speechSynthesis.cancel();
    } catch (_) {}
  }

  // ------------------------------------------------------------ screen

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 900, maxHeight: screen.height * 0.92),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 16, 16, 16),
          child: _events.isEmpty
              ? _empty()
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _title(),
                    const SizedBox(height: 12),
                    Expanded(child: _visual(_events[_index])),
                    const SizedBox(height: 12),
                    _said(_events[_index]),
                    const SizedBox(height: 12),
                    _controls(),
                  ],
                ),
        ),
      ),
    );
  }

  Widget _empty() => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _title(),
          const SizedBox(height: 16),
          Text('Nothing to replay in this session.', style: AppText.wBody.copyWith(color: AppColors.navy)),
        ],
      );

  Widget _title() {
    final e = _events.isEmpty ? null : _events[_index];
    return Row(
      children: [
        const Icon(Icons.replay_circle_filled_outlined, color: AppColors.teal, size: 28),
        const SizedBox(width: 10),
        Expanded(
          child: Semantics(
            header: true,
            child: Text(
              e == null ? 'Replay' : 'Replay · ${Format.dayTime(e.time)}',
              style: AppText.wSection.copyWith(color: AppColors.navy),
            ),
          ),
        ),
        IconButton(tooltip: 'Close', onPressed: () => Navigator.of(context).pop(), icon: const Icon(Icons.close)),
      ],
    );
  }

  /// The picture with boxes, or the radar when no picture was kept.
  Widget _visual(SessionEvent e) {
    final image = e.image;
    if (image != null) {
      final ratio = (e.width > 0 && e.height > 0) ? e.width / e.height : 4 / 3;
      return Center(
        child: AspectRatio(
          aspectRatio: ratio,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: LayoutBuilder(
              builder: (context, box) => Stack(
                fit: StackFit.expand,
                children: [
                  Image.memory(
                    image,
                    fit: BoxFit.fill,
                    gaplessPlayback: true, // no flicker from one picture to the next
                    semanticLabel: 'What the phone camera saw. ${e.text}',
                  ),
                  for (final o in e.objects) ..._box(o, box.biggest),
                  if (e.isAlert) _alertFrame(e),
                ],
              ),
            ),
          ),
        ),
      );
    }
    return Container(
      decoration: BoxDecoration(color: AppColors.navy, borderRadius: BorderRadius.circular(18)),
      child: Stack(
        children: [
          Positioned.fill(
            child: Semantics(
              label: 'Radar: ${e.objects.map((o) => '${o['name']} ${o['position']}').join(', ')}',
              child: CustomPaint(painter: _RadarPainter(e.objects)),
            ),
          ),
          Positioned(
            left: 14,
            top: 12,
            right: 14,
            child: Text(
              'No picture for this moment ("Keep pictures for replay" was off): '
              'objects shown as the user was told.',
              style: AppText.wSmall.copyWith(color: AppColors.white.withValues(alpha: 0.75), fontSize: 13),
            ),
          ),
          if (e.isAlert) _alertFrame(e),
        ],
      ),
    );
  }

  Widget _alertFrame(SessionEvent e) => Positioned.fill(
        child: IgnorePointer(
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: Border.all(color: AppColors.red, width: e.alertLevel == 'stop' ? 8 : 4),
              borderRadius: BorderRadius.circular(18),
            ),
          ),
        ),
      );

  /// Same drawing as the Live page: box [left, top, right, bottom] in fractions.
  List<Widget> _box(Map<String, dynamic> o, Size size) {
    final b = (o['box'] as List?)?.map((v) => (v as num).toDouble()).toList();
    if (b == null || b.length != 4) return const [];
    final danger = o['hazard'] == true;
    final color = danger ? AppColors.red : AppColors.teal;
    final left = b[0] * size.width, top = b[1] * size.height;
    final width = (b[2] - b[0]) * size.width, height = (b[3] - b[1]) * size.height;
    final distance = o['distance_m'] is num ? ' · ${Format.meters(o['distance_m'] as num)}' : '';
    return [
      Positioned(
        left: left,
        top: top,
        width: width,
        height: height,
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: Border.all(color: color, width: 3),
            borderRadius: BorderRadius.circular(8),
          ),
        ),
      ),
      Positioned(
        left: left,
        top: top < 30 ? top + 4 : top - 28,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(6)),
          child: Text('${o['name']} · ${o['position']}$distance',
              style: AppText.wSmall.copyWith(color: AppColors.white, fontWeight: FontWeight.w700)),
        ),
      ),
    ];
  }

  /// What the user was told at that moment.
  Widget _said(SessionEvent e) {
    final alert = e.isAlert;
    final label = alert ? (e.alertLevel == 'stop' ? 'Stop' : 'Careful') : (e.isQuestion ? 'Question' : 'Description');
    final color = alert ? AppColors.red : (e.isQuestion ? AppColors.navy : AppColors.tealDark);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: alert ? AppColors.redTint : AppColors.gray100,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('$label · ${Format.time(e.time)}:${e.time!.second.toString().padLeft(2, '0')}',
              style: AppText.wSmall.copyWith(color: color, fontWeight: FontWeight.w700)),
          if (e.isQuestion && (e.question ?? '').isNotEmpty) ...[
            const SizedBox(height: 4),
            Text('“${e.question}”', style: AppText.wBody.copyWith(color: AppColors.navy, fontStyle: FontStyle.italic)),
          ],
          const SizedBox(height: 4),
          Text(e.text, style: AppText.wBody.copyWith(color: AppColors.charcoal, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }

  Widget _controls() {
    final totalMs = math.max(1, _total.inMilliseconds).toDouble();
    return Column(
      children: [
        Row(
          children: [
            IconButton.filled(
              tooltip: _playing ? 'Pause' : 'Play',
              onPressed: () => _playing ? setState(_pause) : _play(),
              style: IconButton.styleFrom(backgroundColor: AppColors.navy),
              icon: Icon(_playing ? Icons.pause : Icons.play_arrow, color: AppColors.white),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Slider(
                value: _position.inMilliseconds.clamp(0, totalMs.toInt()).toDouble(),
                max: totalMs,
                activeColor: AppColors.teal,
                label: 'Event ${_index + 1}',
                onChanged: (v) => _jumpTo(Duration(milliseconds: v.round())),
              ),
            ),
            Text('${_index + 1} / ${_events.length}', style: AppText.wSmall.copyWith(color: AppColors.muted)),
          ],
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            for (final s in const [1.0, 2.0, 4.0]) _speedButton(s),
            const SizedBox(width: 12),
            TextButton.icon(
              onPressed: () {
                setState(() => _sound = !_sound);
                if (!_sound) _stopVoice();
              },
              icon: Icon(_sound ? Icons.volume_up : Icons.volume_off),
              label: Text(_sound ? 'Sound on' : 'Sound off'),
            ),
            IconButton(
              tooltip: 'Previous',
              onPressed: _index > 0 ? () => _jumpTo(_marks[_index - 1]) : null,
              icon: const Icon(Icons.skip_previous),
            ),
            IconButton(
              tooltip: 'Next',
              onPressed: _index < _events.length - 1 ? () => _jumpTo(_marks[_index + 1]) : null,
              icon: const Icon(Icons.skip_next),
            ),
          ],
        ),
      ],
    );
  }

  Widget _speedButton(double s) {
    final on = _speed == s;
    return Semantics(
      selected: on,
      button: true,
      child: TextButton(
        onPressed: () => setState(() => _speed = s),
        style: TextButton.styleFrom(
          backgroundColor: on ? AppColors.navy : AppColors.white,
          foregroundColor: on ? AppColors.white : AppColors.charcoal,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: BorderSide(color: on ? AppColors.navy : AppColors.border),
          ),
        ),
        child: Text('${s.toInt()}×'),
      ),
    );
  }
}

/// Top view: the user at the bottom center, rings at 1 to 5 m, each object at
/// its side (left / center / right) and distance. Red = danger.
class _RadarPainter extends CustomPainter {
  _RadarPainter(this.objects);

  final List<Map<String, dynamic>> objects;
  static const _maxMeters = 5.0;

  @override
  void paint(Canvas canvas, Size size) {
    final me = Offset(size.width / 2, size.height - 28);
    final radius = math.min(size.width / 2 - 20, size.height - 70);
    if (radius <= 20) return;

    final ring = Paint()
      ..color = const Color(0x40FFFFFF)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    for (var m = 1; m <= _maxMeters; m++) {
      final r = radius * m / _maxMeters;
      canvas.drawArc(Rect.fromCircle(center: me, radius: r), math.pi, math.pi, false, ring);
      _text(canvas, '$m m', me + Offset(r + 4, -14), const Color(0x99FFFFFF), 12);
    }
    canvas.drawCircle(me, 9, Paint()..color = AppColors.teal);
    _text(canvas, 'You', me + const Offset(-14, 12), const Color(0xFFFFFFFF), 12);

    // Several objects on the same side: spread them a little.
    final perSide = <String, int>{};
    for (final o in objects) {
      final side = '${o['position'] ?? 'center'}';
      final n = perSide[side] = (perSide[side] ?? 0) + 1;
      final base = switch (side) {
        'left' => -50.0,
        'right' => 50.0,
        _ => 0.0,
      };
      final angle = (base + (n - 1) * 12 * (n.isEven ? -1 : 1)) * math.pi / 180; // 0 = straight ahead
      final meters = ((o['distance_m'] as num?)?.toDouble() ?? 3).clamp(0.3, _maxMeters);
      final r = radius * meters / _maxMeters;
      final point = me + Offset(math.sin(angle) * r, -math.cos(angle) * r);
      final danger = o['hazard'] == true;
      canvas.drawCircle(point, 11, Paint()..color = danger ? AppColors.red : AppColors.sun);
      _text(canvas, '${o['name']} · ${(o['distance_m'] as num?)?.toStringAsFixed(1) ?? '?'} m', point + const Offset(14, -9),
          const Color(0xFFFFFFFF), 14);
    }
  }

  void _text(Canvas canvas, String text, Offset at, Color color, double size) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: TextStyle(color: color, fontSize: size, fontWeight: FontWeight.w600)),
      textDirection: TextDirection.ltr,
    )..layout();
    painter.paint(canvas, at);
  }

  @override
  bool shouldRepaint(_RadarPainter old) => old.objects != objects;
}
