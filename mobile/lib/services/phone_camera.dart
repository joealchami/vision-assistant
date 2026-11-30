import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:http/http.dart' as http;
import 'package:image/image.dart' as img;

import '../config.dart';

/// No camera on this device (shown on the live screen).
class CameraUnavailable implements Exception {
  const CameraUnavailable(this.message);
  final String message;
  @override
  String toString() => message;
}

/// The phone's camera, seen by the live screen (step 6.20b). Two kinds:
///
/// - [StreamCamera] ("Live video" ON, the default): the camera is opened with WebRTC and
///   streamed LIVE to the AI server (doctor's requirement). The photos for descriptions
///   and questions are frames of that same stream. The family watches it on the server's
///   live page, faces blurred by the server.
/// - [PluginCamera] ("Live video" OFF): the camera plugin, a photo every 2 s, as before.
///
/// Android lets only one of them use the camera at a time, so the app uses one or the
/// other. If live video cannot start, the app falls back to photos by itself: it never
/// stays without a camera because of streaming.
abstract class PhoneCamera {
  /// true = the live video kind (even while it is reconnecting to the server).
  bool get isLive;

  bool get ready;

  /// A photo is being taken right now: never two at once.
  bool get busy;

  /// true while the video really reaches the server.
  ValueListenable<bool> get streamingNow;

  /// The camera photo (JPEG, not yet shrunk), or null if none could be taken.
  Future<Uint8List?> takeJpeg();

  /// The camera image filling the screen, with [overlay] (the object boxes) lined up on it.
  Widget preview(Widget overlay);

  /// Starts sending the live video for this session (nothing for [PluginCamera]).
  void startStreaming(String sessionId) {}

  Future<void> dispose();

  static Future<PhoneCamera> open({required bool liveVideo}) async {
    if (liveVideo) {
      // Step 6.26: never wait for ever. Coming back to the app, the camera could still be
      // closing; opening it for live video then never finished: no camera, no session,
      // and voice control stayed paused. After 8 s: photos instead (and the late camera,
      // if it opens after all, is closed at once so it does not block the other one).
      final opening = StreamCamera.open();
      try {
        return await opening.timeout(const Duration(seconds: 8));
      } on TimeoutException {
        debugPrint('Vision Assistant: live video camera did not open in 8 s, using photos');
        unawaited(opening.then((late) => late.dispose(), onError: (_) {}));
      } catch (e) {
        debugPrint('Vision Assistant: live video could not start ($e), using photos');
      }
    }
    return PluginCamera.open();
  }
}

// =========================================================================
// Photos only: the camera plugin (as before step 6.20)
// =========================================================================
class PluginCamera extends PhoneCamera {
  PluginCamera._(this._controller);

  final CameraController _controller;
  static final _never = ValueNotifier<bool>(false);

  static Future<PluginCamera> open() async {
    final cameras = await availableCameras();
    if (cameras.isEmpty) throw const CameraUnavailable('No camera found on this device.');
    // Use the back camera: it points where the user is going.
    final back = cameras.firstWhere(
      (c) => c.lensDirection == CameraLensDirection.back,
      orElse: () => cameras.first,
    );
    final controller = CameraController(back, ResolutionPreset.medium, enableAudio: false);
    await controller.initialize();
    return PluginCamera._(controller);
  }

  @override
  bool get isLive => false;

  @override
  bool get ready => _controller.value.isInitialized;

  @override
  bool get busy => _controller.value.isTakingPicture;

  @override
  ValueListenable<bool> get streamingNow => _never;

  /// Take the photo, read it, then delete the file (privacy + phone storage).
  @override
  Future<Uint8List?> takeJpeg() async {
    final file = await _controller.takePicture();
    final bytes = await file.readAsBytes();
    unawaited(File(file.path).delete().then((_) {}, onError: (_) {}));
    return bytes;
  }

  /// Makes the camera image cover the whole screen without stretching it.
  /// The object boxes sit inside the same box as the image, so they line up with it.
  @override
  Widget preview(Widget overlay) {
    final size = _controller.value.previewSize;
    if (size == null) return CameraPreview(_controller);
    return ClipRect(
      child: FittedBox(
        fit: BoxFit.cover,
        child: SizedBox(
          // The camera reports its size in landscape; the phone is portrait.
          width: size.height,
          height: size.width,
          child: Stack(
            children: [
              Positioned.fill(child: CameraPreview(_controller)),
              Positioned.fill(child: overlay),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Future<void> dispose() => _controller.dispose();
}

// =========================================================================
// Live video: WebRTC to the AI server (step 6.20b)
// =========================================================================
class StreamCamera extends PhoneCamera {
  StreamCamera._(this._stream, this._renderer);

  final MediaStream _stream;
  final RTCVideoRenderer _renderer;
  final ValueNotifier<bool> _streaming = ValueNotifier<bool>(false);
  RTCPeerConnection? _peer;
  String _sessionId = '';
  bool _busy = false;
  bool _closed = false;
  Timer? _retry;

  int _failures = 0; // step 6.22: waits longer and longer when the network blocks live video

  static Future<StreamCamera> open() async {
    final stream = await navigator.mediaDevices.getUserMedia({
      'audio': false, // never the microphone: only the picture is streamed
      'video': {
        'facingMode': 'environment', // the back camera
        'width': {'ideal': 1280},
        'height': {'ideal': 720},
        'frameRate': {'ideal': 15},
      },
    });
    if (stream.getVideoTracks().isEmpty) {
      await stream.dispose();
      throw const CameraUnavailable('No camera found on this device.');
    }
    final renderer = RTCVideoRenderer();
    await renderer.initialize();
    renderer.srcObject = stream;
    return StreamCamera._(stream, renderer);
  }

  @override
  bool get isLive => true;

  @override
  bool get ready => !_closed;

  @override
  bool get busy => _busy;

  @override
  ValueListenable<bool> get streamingNow => _streaming;

  /// One frame of the live video, as a JPEG.
  @override
  Future<Uint8List?> takeJpeg() async {
    if (_busy || _closed) return null;
    _busy = true;
    try {
      final buffer = await _stream.getVideoTracks().first.captureFrame();
      return await compute(_asJpeg, buffer.asUint8List());
    } finally {
      _busy = false;
    }
  }

  /// captureFrame gives a JPEG on Android (already turned upright), a PNG on some phones:
  /// always send a JPEG, as the API contract asks.
  static Uint8List _asJpeg(Uint8List bytes) {
    final isJpeg = bytes.length > 2 && bytes[0] == 0xFF && bytes[1] == 0xD8;
    if (isJpeg) return bytes;
    final decoded = img.decodeImage(bytes);
    return decoded == null ? bytes : img.encodeJpg(decoded, quality: 90);
  }

  @override
  Widget preview(Widget overlay) {
    return ValueListenableBuilder<RTCVideoValue>(
      valueListenable: _renderer,
      builder: (context, value, _) {
        final ratio = value.aspectRatio > 0 ? value.aspectRatio : 9 / 16;
        return ClipRect(
          child: FittedBox(
            fit: BoxFit.cover,
            child: SizedBox(
              width: 1000 * ratio,
              height: 1000,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: RTCVideoView(
                      _renderer,
                      objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitContain,
                    ),
                  ),
                  Positioned.fill(child: overlay),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  void startStreaming(String sessionId) {
    _sessionId = sessionId;
    unawaited(_connect());
  }

  /// Offer -> the server's /stream/phone -> its answer. On the same Wi-Fi, no STUN server
  /// is needed. If the server is not there, try again a bit later (the camera keeps working).
  Future<void> _connect() async {
    if (_closed || _sessionId.isEmpty) return;
    _retry?.cancel();
    await _closePeer();
    try {
      final peer = await createPeerConnection({'iceServers': <Map<String, dynamic>>[], 'sdpSemantics': 'unified-plan'});
      if (_closed) {
        await peer.close();
        return;
      }
      _peer = peer;
      final gathered = Completer<void>();
      peer.onIceGatheringState = (state) {
        if (state == RTCIceGatheringState.RTCIceGatheringStateComplete && !gathered.isCompleted) {
          gathered.complete();
        }
      };
      peer.onConnectionState = (state) {
        if (state == RTCPeerConnectionState.RTCPeerConnectionStateConnected) {
          _streaming.value = true;
          _failures = 0;
        } else if (state == RTCPeerConnectionState.RTCPeerConnectionStateFailed ||
            state == RTCPeerConnectionState.RTCPeerConnectionStateDisconnected ||
            state == RTCPeerConnectionState.RTCPeerConnectionStateClosed) {
          _streaming.value = false;
          if (identical(peer, _peer)) _retryLater();
        }
      };
      for (final track in _stream.getVideoTracks()) {
        await peer.addTrack(track, _stream);
      }
      final offer = await peer.createOffer({});
      await peer.setLocalDescription(offer);
      await gathered.future.timeout(const Duration(seconds: 3), onTimeout: () {});
      final local = await peer.getLocalDescription() ?? offer;
      final response = await http
          .post(
            Uri.parse('${AppConfig.serverUrl}/stream/phone'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'session_id': _sessionId, 'sdp': local.sdp, 'type': local.type}),
          )
          .timeout(const Duration(seconds: 8));
      if (response.statusCode != 200) {
        throw Exception('the server answered ${response.statusCode}');
      }
      final answer = jsonDecode(response.body) as Map<String, dynamic>;
      if (_closed || !identical(peer, _peer)) return;
      await peer.setRemoteDescription(RTCSessionDescription(answer['sdp'] as String?, answer['type'] as String?));
    } catch (e) {
      debugPrint('Vision Assistant: live video not sent ($e)');
      _streaming.value = false;
      _retryLater();
    }
  }

  /// 5 s, 10 s, 20 s, 40 s, then every minute. Some networks (a university Wi-Fi) let the
  /// photos through but block live video: the camera and the photos keep working, and the
  /// phone does not rebuild a connection every few seconds for nothing.
  void _retryLater() {
    if (_closed) return;
    _retry?.cancel();
    final seconds = _failures >= 4 ? 60 : 5 << _failures; // 5, 10, 20, 40, 60
    _failures++;
    debugPrint('Vision Assistant: live video, next try in $seconds s');
    _retry = Timer(Duration(seconds: seconds), () => unawaited(_connect()));
  }

  Future<void> _closePeer() async {
    final peer = _peer;
    _peer = null;
    if (peer != null) {
      try {
        await peer.close();
      } catch (_) {}
    }
  }

  @override
  Future<void> dispose() async {
    _closed = true;
    _retry?.cancel();
    _streaming.value = false;
    await _closePeer();
    for (final track in _stream.getTracks()) {
      await track.stop(); // the camera light goes off
    }
    await _stream.dispose();
    _renderer.srcObject = null;
    await _renderer.dispose();
  }
}
