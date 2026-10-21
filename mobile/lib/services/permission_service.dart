import 'package:permission_handler/permission_handler.dart';

/// What the app knows about one permission.
/// - granted: the user said yes.
/// - canAsk:  never asked yet, or said no once: the phone's popup can still appear.
/// - blocked: said "don't allow" for good: only the phone's Settings can change it.
enum AccessState { granted, canAsk, blocked }

/// All permission checks in one place, for Android and iPhone.
class PermissionService {
  PermissionService._();

  /// The camera is required. Checked every time the app opens.
  static Future<AccessState> camera() async => _toState(await Permission.camera.status);

  /// The microphone is optional: only voice questions need it.
  static Future<AccessState> microphone() async => _toState(await Permission.microphone.status);

  /// Shows the phone's own popups for the camera and the microphone.
  /// Returns the camera result, because the camera is the one the app needs.
  static Future<AccessState> askCameraAndMicrophone() async {
    final results = await [Permission.camera, Permission.microphone].request();
    return _toState(results[Permission.camera] ?? PermissionStatus.denied);
  }

  /// Opens this app's page in the phone's Settings.
  static Future<bool> openPhoneSettings() => openAppSettings();

  static AccessState _toState(PermissionStatus status) {
    if (status.isGranted || status.isLimited) return AccessState.granted;
    if (status.isPermanentlyDenied || status.isRestricted) return AccessState.blocked;
    return AccessState.canAsk;
  }
}
