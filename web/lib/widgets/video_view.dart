import 'dart:async';
import 'dart:js_interop';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:web/web.dart' as web;

import '../services/dashboard_data.dart';
import '../theme/app_colors.dart';
import '../theme/app_text.dart';
import 'format.dart';

/// The session video (step 6.13b): every photo the phone took (about every 2 s,
/// when "Record session video" is on), played in order like a recording, with
/// the boxes, the sentence as a caption, and the voice.
///
/// "Download video" makes a real .webm file from the same pictures (drawn on a
/// canvas and recorded by the browser), to keep or to show in a presentation.
class VideoView extends StatefulWidget {
  const VideoView({super.key, required this.uid, required this.session});

  final String uid;
  final SessionInfo session;

  static Future<void> open(BuildContext context, {required String uid, required SessionInfo session}) =>
      showDialog<void>(context: context, builder: (_) => VideoView(uid: uid, session: session));

  @override
  State<VideoView> createState() => _VideoViewState();
}

class _VideoViewState extends State<VideoView> {
  static const _maxGap = Duration(seconds: 6); // longer pauses are shortened
  static const _tick = Duration(milliseconds: 100);

  late final Future<List<VideoFrame>> _loading = DashboardData.framesOf(widget.uid, widget.session.id);
  List<VideoFrame> _frames = const [];
  List<Duration> _marks = const [];
  Duration _total = Duration.zero;

  Duration _position = Duration.zero;
  bool _playing = false;
  double _speed = 1;
  bool _sound = true;
  String? _lastSpoken;
  Timer? _timer;

  bool _exporting = false;
  double _exportDone = 0;

  @override
  void initState() {
    super.initState();
    _loading.then((frames) {
      if (!mounted) return;
      setState(() {
        _frames = frames;
        _marks = _buildMarks(frames);
        _total = frames.isEmpty ? Duration.zero : _marks.last + const Duration(seconds: 2);
      });
      if (frames.isNotEmpty) _play();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _stopVoice();
    super.dispose();
  }

  static List<Duration> _buildMarks(List<VideoFrame> frames) {
    final marks = <Duration>[];
    var clock = Duration.zero;
    for (var i = 0; i < frames.length; i++) {
      if (i > 0) {
        final gap = frames[i].time.difference(frames[i - 1].time);
        clock += gap > _maxGap ? _maxGap : (gap.isNegative ? Duration.zero : gap);
      }
      marks.add(clock);
    }
    return marks;
  }

  int get _index {
    var found = 0;
    for (var i = 0; i < _marks.length; i++) {
      if (_marks[i] <= _position) found = i;
    }
    return found;
  }

  // ------------------------------------------------------------ playing

  void _play() {
    if (_position >= _total) {
      _position = Duration.zero;
      _lastSpoken = null;
    }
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
    _lastSpoken = null;
    _stopVoice();
    if (_playing) _speakIfNew();
  }

  /// Like the app: a sentence is said again only when it changes.
  void _speakIfNew() {
    if (!_playing || !_sound || _frames.isEmpty) return;
    final text = _frames[_index].text;
    if (text.isEmpty || text == _lastSpoken) return;
    _lastSpoken = text;
    try {
      final voice = web.window.speechSynthesis;
      voice.cancel();
      voice.speak(web.SpeechSynthesisUtterance(text)
        ..lang = switch (widget.session.language) {
          'ar' => 'ar-SA',
          'fr' => 'fr-FR',
          _ => 'en-US',
        }
        ..rate = math.min(_speed, 2).toDouble());
    } catch (_) {}
  }

  void _stopVoice() {
    try {
      web.window.speechSynthesis.cancel();
    } catch (_) {}
  }

  // ------------------------------------------------------------ download (.webm)

  /// Draws every picture on a canvas at the chosen speed while the browser
  /// records the canvas: the result is a normal video file.
  Future<void> _download() async {
    if (_frames.isEmpty || _exporting) return;
    _pause();
    setState(() {
      _exporting = true;
      _exportDone = 0;
    });
    try {
      final first = _frames.first;
      final w = first.width > 0 ? first.width : 640;
      final h = first.height > 0 ? first.height : 480;
      final canvas = web.HTMLCanvasElement()
        ..width = w
        ..height = h;
      final ctx = canvas.getContext('2d') as web.CanvasRenderingContext2D;

      final type = web.MediaRecorder.isTypeSupported('video/webm;codecs=vp9') ? 'video/webm;codecs=vp9' : 'video/webm';
      final recorder = web.MediaRecorder(canvas.captureStream(15), web.MediaRecorderOptions(mimeType: type));
      final chunks = <web.Blob>[];
      final stopped = Completer<void>();
      recorder.ondataavailable = ((web.BlobEvent e) {
        if (e.data.size > 0) chunks.add(e.data);
      }).toJS;
      recorder.onstop = ((web.Event _) {
        if (!stopped.isCompleted) stopped.complete();
      }).toJS;
      recorder.start(1000);

      final speed = _speed; // the video plays at the speed chosen now
      for (var i = 0; i < _frames.length; i++) {
        if (!mounted) break;
        final frame = _frames[i];
        final picture = await _imageOf(frame);
        final next = i + 1 < _marks.length ? _marks[i + 1] : _marks[i] + const Duration(seconds: 2);
        final hold = Duration(milliseconds: ((next - _marks[i]).inMilliseconds / speed).round());
        final until = DateTime.now().add(hold);
        // Paint again and again while the picture stays, so the video keeps running.
        do {
          _paint(ctx, picture, frame, w, h);
          await Future<void>.delayed(const Duration(milliseconds: 100));
        } while (DateTime.now().isBefore(until));
        if (mounted) setState(() => _exportDone = (i + 1) / _frames.length);
      }

      recorder.stop();
      await stopped.future.timeout(const Duration(seconds: 10), onTimeout: () {});
      final video = web.Blob(chunks.toJS, web.BlobPropertyBag(type: 'video/webm'));
      final url = web.URL.createObjectURL(video);
      final link = web.HTMLAnchorElement()
        ..href = url
        ..download = 'vision-assistant-${widget.session.id}.webm';
      web.document.body?.append(link);
      link.click();
      link.remove();
      Timer(const Duration(seconds: 30), () => web.URL.revokeObjectURL(url));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text('Video not made: $e')));
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  static Future<web.HTMLImageElement> _imageOf(VideoFrame frame) async {
    final blob = web.Blob([frame.image.toJS].toJS, web.BlobPropertyBag(type: 'image/jpeg'));
    final url = web.URL.createObjectURL(blob);
    final picture = web.HTMLImageElement()..src = url;
    await picture.decode().toDart;
    web.URL.revokeObjectURL(url);
    return picture;
  }

  /// One video picture: the photo, the boxes, the time, the caption, the alert frame.
  static void _paint(web.CanvasRenderingContext2D ctx, web.HTMLImageElement picture, VideoFrame f, int w, int h) {
    ctx.drawImage(picture, 0, 0, w, h);

    for (final o in f.objects) {
      final b = (o['box'] as List?)?.map((v) => (v as num).toDouble()).toList();
      if (b == null || b.length != 4) continue;
      final color = o['hazard'] == true ? '#B42318' : '#087F8C';
      final x = b[0] * w, y = b[1] * h;
      ctx
        ..lineWidth = 3
        ..strokeStyle = color.toJS
        ..strokeRect(x, y, (b[2] - b[0]) * w, (b[3] - b[1]) * h);
      final label = '${o['name']} · ${o['position']}'
          '${o['distance_m'] is num ? ' · ${Format.meters(o['distance_m'] as num)}' : ''}';
      ctx.font = 'bold 14px sans-serif';
      final labelWidth = ctx.measureText(label).width + 12;
      final labelTop = y < 24 ? y + 2 : y - 22;
      ctx
        ..fillStyle = color.toJS
        ..fillRect(x, labelTop, labelWidth, 20)
        ..fillStyle = '#FFFFFF'.toJS
        ..fillText(label, x + 6, labelTop + 15);
    }

    // The time, top left.
    final t = f.time;
    final time = '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}:'
        '${t.second.toString().padLeft(2, '0')}';
    ctx
      ..font = 'bold 14px sans-serif'
      ..fillStyle = 'rgba(20,43,74,0.8)'.toJS
      ..fillRect(8, 8, 80, 22)
      ..fillStyle = '#FFFFFF'.toJS
      ..fillText(time, 16, 24);

    // The sentence, as a caption at the bottom.
    if (f.text.isNotEmpty) {
      ctx
        ..fillStyle = 'rgba(20,43,74,0.85)'.toJS
        ..fillRect(0, h - 44, w, 44)
        ..font = '17px sans-serif'
        ..fillStyle = '#FFFFFF'.toJS
        ..fillText(f.text, 12, h - 16, w - 24);
    }

    // Alerts: a red frame (thicker for Stop).
    if (f.alertLevel != null) {
      final thick = f.alertLevel == 'stop' ? 10 : 6;
      ctx
        ..lineWidth = thick
        ..strokeStyle = '#B42318'.toJS
        ..strokeRect(thick / 2, thick / 2, w - thick.toDouble(), h - thick.toDouble());
    }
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
          child: FutureBuilder<List<VideoFrame>>(
            future: _loading,
            builder: (context, snap) {
              if (snap.hasError) return _message('Could not load the video: ${snap.error}');
              if (!snap.hasData) {
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _title(null),
                    const SizedBox(height: 24),
                    const Center(child: CircularProgressIndicator(color: AppColors.teal)),
                    const SizedBox(height: 12),
                    Center(child: Text('Loading the video…', style: AppText.wBody.copyWith(color: AppColors.muted))),
                    const SizedBox(height: 24),
                  ],
                );
              }
              if (_frames.isEmpty) return _message('No video was recorded in this session.');
              final f = _frames[_index];
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _title(f),
                  const SizedBox(height: 12),
                  Expanded(child: _picture(f)),
                  const SizedBox(height: 12),
                  _controls(),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _message(String text) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _title(null),
          const SizedBox(height: 16),
          Text(text, style: AppText.wBody.copyWith(color: AppColors.navy)),
          const SizedBox(height: 8),
        ],
      );

  Widget _title(VideoFrame? f) => Row(
        children: [
          const Icon(Icons.movie_outlined, color: AppColors.navy, size: 28),
          const SizedBox(width: 10),
          Expanded(
            child: Semantics(
              header: true,
              child: Text(
                f == null ? 'Session video' : 'Session video · ${Format.dayTime(f.time)}',
                style: AppText.wSection.copyWith(color: AppColors.navy),
              ),
            ),
          ),
          IconButton(tooltip: 'Close', onPressed: () => Navigator.of(context).pop(), icon: const Icon(Icons.close)),
        ],
      );

  Widget _picture(VideoFrame f) {
    final ratio = (f.width > 0 && f.height > 0) ? f.width / f.height : 4 / 3;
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
                  f.image,
                  fit: BoxFit.fill,
                  gaplessPlayback: true,
                  semanticLabel: 'What the phone camera saw. ${f.text}',
                ),
                for (final o in f.objects) ..._box(o, box.biggest),
                if (f.text.isNotEmpty)
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      color: AppColors.navy.withValues(alpha: 0.85),
                      child: Text(f.text, style: AppText.wBody.copyWith(color: AppColors.white)),
                    ),
                  ),
                if (f.alertLevel != null)
                  Positioned.fill(
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          border: Border.all(color: AppColors.red, width: f.alertLevel == 'stop' ? 8 : 4),
                          borderRadius: BorderRadius.circular(18),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _box(Map<String, dynamic> o, Size size) {
    final b = (o['box'] as List?)?.map((v) => (v as num).toDouble()).toList();
    if (b == null || b.length != 4) return const [];
    final color = o['hazard'] == true ? AppColors.red : AppColors.teal;
    final left = b[0] * size.width, top = b[1] * size.height;
    final distance = o['distance_m'] is num ? ' · ${Format.meters(o['distance_m'] as num)}' : '';
    return [
      Positioned(
        left: left,
        top: top,
        width: (b[2] - b[0]) * size.width,
        height: (b[3] - b[1]) * size.height,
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

  Widget _controls() {
    final totalMs = math.max(1, _total.inMilliseconds).toDouble();
    return Column(
      children: [
        Row(
          children: [
            IconButton.filled(
              tooltip: _playing ? 'Pause' : 'Play',
              onPressed: _exporting ? null : () => _playing ? setState(_pause) : _play(),
              style: IconButton.styleFrom(backgroundColor: AppColors.navy),
              icon: Icon(_playing ? Icons.pause : Icons.play_arrow, color: AppColors.white),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Slider(
                value: _position.inMilliseconds.clamp(0, totalMs.toInt()).toDouble(),
                max: totalMs,
                activeColor: AppColors.teal,
                onChanged: _exporting ? null : (v) => _jumpTo(Duration(milliseconds: v.round())),
              ),
            ),
            Text(_clock(_position), style: AppText.wSmall.copyWith(color: AppColors.muted)),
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
            const SizedBox(width: 12),
            _exporting
                ? Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: 140,
                        child: LinearProgressIndicator(value: _exportDone, color: AppColors.teal),
                      ),
                      const SizedBox(width: 8),
                      Text('Making the video… ${(_exportDone * 100).round()}%',
                          style: AppText.wSmall.copyWith(color: AppColors.muted)),
                    ],
                  )
                : TextButton.icon(
                    onPressed: _download,
                    icon: const Icon(Icons.download),
                    label: Text('Download video (${_speed.toInt()}×)'),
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
        onPressed: _exporting ? null : () => setState(() => _speed = s),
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

  static String _clock(Duration d) =>
      '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';
}
