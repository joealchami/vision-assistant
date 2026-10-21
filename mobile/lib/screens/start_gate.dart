import 'package:flutter/material.dart';

import '../app_settings.dart';
import '../services/permission_service.dart';
import '../theme/app_colors.dart';
import 'live_screen.dart';
import 'permission_screen.dart';
import 'start_confirm_screen.dart';

/// The "door" before the camera.
///
/// Every time the app opens, and every time the user comes back to it,
/// it checks the camera permission and decides what to show:
///   permission not given yet  -> PermissionScreen (explains, then the phone asks)
///   permission turned off     -> PermissionScreen in "blocked" mode (open Settings)
///   permission given          -> StartConfirmScreen (only if that option is on)
///                                then LiveScreen
/// The camera never turns on without permission.
class StartGate extends StatefulWidget {
  const StartGate({super.key});

  @override
  State<StartGate> createState() => _StartGateState();
}

enum _Step { checking, askPermission, blocked, confirmStart, live }

class _StartGateState extends State<StartGate> with WidgetsBindingObserver {
  _Step _step = _Step.checking;

  /// True once the user tapped Start on the confirm screen (for this opening).
  bool _startConfirmed = false;

  /// True while the phone's permission popup is showing.
  bool _asking = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _check();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Called when the app goes to the background and comes back,
  /// for example after the user changed the permission in Settings.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !_asking) _check();
  }

  Future<void> _check() async {
    final camera = await PermissionService.camera();
    if (!mounted) return;

    final _Step next;
    switch (camera) {
      case AccessState.granted:
        final mustConfirm = AppSettings.askBeforeStartingCamera && !_startConfirmed;
        next = mustConfirm ? _Step.confirmStart : _Step.live;
      case AccessState.canAsk:
        next = _Step.askPermission;
      case AccessState.blocked:
        next = _Step.blocked;
    }
    if (next != _step) setState(() => _step = next);
  }

  Future<void> _allow() async {
    _asking = true;
    await PermissionService.askCameraAndMicrophone();
    _asking = false;
    await _check();
  }

  @override
  Widget build(BuildContext context) {
    return switch (_step) {
      _Step.checking => const Scaffold(
          body: Center(child: CircularProgressIndicator(color: AppColors.teal)),
        ),
      _Step.askPermission => PermissionScreen(
          key: const ValueKey('ask'),
          blocked: false,
          onAllow: _allow,
          onCheckAgain: _check,
        ),
      _Step.blocked => PermissionScreen(
          key: const ValueKey('blocked'),
          blocked: true,
          onAllow: _allow,
          onCheckAgain: _check,
        ),
      _Step.confirmStart => StartConfirmScreen(
          onStart: () {
            _startConfirmed = true;
            _check();
          },
        ),
      _Step.live => const LiveScreen(),
    };
  }
}
