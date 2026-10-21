import 'voice/speaker.dart';
import 'voice/voice_prompts.dart';

/// The user's choices (language, speed, ...).
///
/// For now they live only in memory, with safe defaults.
/// In step 5 they are saved in Firebase, so they survive a restart
/// and can be changed from the web dashboard.
class AppSettings {
  AppSettings._();

  static AppLanguage language = AppLanguage.en;
  static SpeechSpeed speechSpeed = SpeechSpeed.normal;

  /// Security option in Settings, OFF by default:
  /// show "Start the camera?" each time the app opens.
  static bool askBeforeStartingCamera = false;

  /// Vibration mode for users who cannot hear (built in a later step).
  static bool vibrationMode = false;
}
