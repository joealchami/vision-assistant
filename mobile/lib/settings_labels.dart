import 'app_settings.dart';
import 'voice/morse.dart';
import 'voice/speaker.dart';
import 'voice/voice_prompts.dart';

/// The words shown (and spoken) for each choice.
/// Shared by "Choose your options" (first time) and Settings, so they always match.
class SettingsLabels {
  SettingsLabels._();

  static const language = {
    AppLanguage.en: 'English',
    AppLanguage.ar: 'العربية',
    AppLanguage.fr: 'Français',
  };

  static const receiveBy = {
    ReceiveBy.voice: 'Voice',
    ReceiveBy.vibration: 'Vibration',
    ReceiveBy.both: 'Both',
  };

  static const askMode = {
    AskMode.doubleTap: 'Double-tap the screen',
    AskMode.holdButton: 'Hold the big button',
    AskMode.volumeButton: 'Press a volume button',
  };

  static const speed = {
    SpeechSpeed.slow: 'Slow',
    SpeechSpeed.normal: 'Normal',
    SpeechSpeed.fast: 'Fast',
  };

  static const morseSpeed = {
    MorseSpeed.slow: 'Slow',
    MorseSpeed.normal: 'Normal',
    MorseSpeed.fast: 'Fast',
  };

  static const detail = {
    Detail.short: 'Short',
    Detail.detailed: 'Detailed',
  };

  /// Automatic description every 2, 3 or 5 seconds.
  /// (The design shows 1 s, but the AI runs on a laptop CPU: 2 s is the fastest
  /// that stays reliable, as agreed in the API contract.)
  static const intervals = [2, 3, 5];
}
