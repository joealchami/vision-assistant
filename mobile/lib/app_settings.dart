import 'config.dart';
import 'voice/speaker.dart';
import 'voice/voice_prompts.dart';

/// The user's choices (language, speed, ...).
///
/// For now they live in memory, with safe defaults.
/// Since step 5.5 a copy is saved in the user's Firestore profile
/// (users/{uid}.settings); reading them back from Firebase comes with
/// the Settings screen (step 6), so the web dashboard can change them too.
class AppSettings {
  AppSettings._();

  static AppLanguage language = AppLanguage.en;
  static SpeechSpeed speechSpeed = SpeechSpeed.normal;

  /// Security option in Settings, OFF by default:
  /// show "Start the camera?" each time the app opens.
  static bool askBeforeStartingCamera = false;

  /// Vibration mode for users who cannot hear (built in a later step).
  static bool vibrationMode = false;

  /// The settings as saved in Firestore (docs/firebase-structure.md).
  static Map<String, Object> toMap() => {
        'language': language.name,
        'speed': speechSpeed.name,
        'intervalSec': AppConfig.describeEvery.inSeconds,
        'vibration': vibrationMode,
        'askBeforeStartingCamera': askBeforeStartingCamera,
      };
}
