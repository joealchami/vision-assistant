import 'package:camera/camera.dart';
import 'package:flutter/material.dart';

import '../app_settings.dart';
import '../theme/app_colors.dart';
import '../theme/app_sizes.dart';
import '../theme/app_text.dart';
import '../voice/speaker.dart';
import '../voice/voice_prompts.dart';
import '../widgets/answer_sheet.dart';

/// Design screen 5: the live camera (main page).
///
/// Step 3.6: shows the live camera and says "Camera on".
/// Step 3.7 adds: a photo every 2 seconds and on tap, sent to the server,
/// with the answer spoken and shown in the sheet.
class LiveScreen extends StatefulWidget {
  const LiveScreen({super.key});

  @override
  State<LiveScreen> createState() => _LiveScreenState();
}

class _LiveScreenState extends State<LiveScreen> with WidgetsBindingObserver {
  CameraController? _camera;
  String _text = 'Starting the camera...';
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _startCamera();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _camera?.dispose();
    super.dispose();
  }

  /// Turn the camera off when the app goes to the background
  /// (privacy, and other apps can use it), and on again when it comes back.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final camera = _camera;
    if (state == AppLifecycleState.inactive || state == AppLifecycleState.paused) {
      if (camera != null) {
        _camera = null;
        camera.dispose();
        if (mounted) setState(() {});
      }
    } else if (state == AppLifecycleState.resumed && _camera == null) {
      _startCamera();
    }
  }

  Future<void> _startCamera() async {
    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        setState(() => _error = 'No camera found on this device.');
        return;
      }
      // Use the back camera: it points where the user is going.
      final back = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );
      final controller = CameraController(back, ResolutionPreset.medium, enableAudio: false);
      await controller.initialize();
      if (!mounted) {
        await controller.dispose();
        return;
      }

      final liveStart = VoicePrompts.get(PromptId.liveStart, AppSettings.language);
      setState(() {
        _camera = controller;
        _error = null;
        _text = liveStart;
      });

      await Speaker.instance.configure(language: AppSettings.language, speed: AppSettings.speechSpeed);
      await Speaker.instance.say(liveStart, priority: SpeechPriority.answer);
    } on CameraException catch (e) {
      if (mounted) setState(() => _error = 'The camera could not start (${e.code}).');
    }
  }

  @override
  Widget build(BuildContext context) {
    final camera = _camera;

    return Scaffold(
      backgroundColor: AppColors.camera,
      body: Stack(
        children: [
          // ---------- The live camera, filling the screen ----------
          Positioned.fill(
            child: Semantics(
              label: 'Live camera view',
              child: camera != null && camera.value.isInitialized
                  ? _fullScreenPreview(camera)
                  : Center(
                      child: Text(
                        _error ?? 'Starting the camera...',
                        textAlign: TextAlign.center,
                        style: AppText.mBody.copyWith(color: AppColors.white),
                      ),
                    ),
            ),
          ),

          // ---------- Top: status pill ----------
          Positioned(
            left: AppSpace.s4,
            right: AppSpace.s4,
            top: 0,
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.only(top: AppSpace.s2),
                child: Row(
                  children: [
                    Container(
                      height: 44,
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      decoration: BoxDecoration(
                        color: AppColors.white,
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(
                              color: camera != null ? AppColors.red : AppColors.muted,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: AppSpace.s2),
                          Text(
                            camera != null ? 'Live · camera on' : 'Camera off',
                            style: AppText.mCaption.copyWith(color: AppColors.navy, fontWeight: FontWeight.w700),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // ---------- Bottom: the answer sheet ----------
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: AnswerSheet(
              text: _text,
              status: 'Step 3.6 · camera only',
              onAsk: () {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Voice questions come in a later step')),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  /// Makes the camera image cover the whole screen without stretching it.
  Widget _fullScreenPreview(CameraController camera) {
    final size = camera.value.previewSize;
    if (size == null) return CameraPreview(camera);
    return FittedBox(
      fit: BoxFit.cover,
      child: SizedBox(
        // The camera reports its size in landscape; the phone is portrait.
        width: size.height,
        height: size.width,
        child: CameraPreview(camera),
      ),
    );
  }
}
