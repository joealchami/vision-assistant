import 'config.dart';
import 'voice/morse.dart';
import 'voice/speaker.dart';
import 'voice/voice_prompts.dart';

/// How the user receives information (design: "Receive information by").
enum ReceiveBy { voice, vibration, both }

/// How the user asks a question (design: "To ask a question").
enum AskMode { doubleTap, holdButton, volumeButton }

/// How much the app says (design: "How much to say").
enum Detail { short, detailed }

/// The user's choices.
///
/// Chosen once in "Choose your options" (first time), changed later in Settings.
/// Saved in the user's Firestore profile (users/{uid}.settings) and loaded every
/// time the app opens, so they follow the user to another phone and the web
/// dashboard can show and change them.
class AppSettings {
  AppSettings._();

  static AppLanguage language = AppLanguage.en;
  static SpeechSpeed speechSpeed = SpeechSpeed.normal;
  static ReceiveBy receiveBy = ReceiveBy.voice;
  static AskMode askMode = AskMode.doubleTap;
  static Detail detail = Detail.short;

  /// "Obstacle alerts": Stop / Careful alerts (red banner, long buzz). On by default.
  static bool obstacleAlerts = true;

  /// "Vibration": short buzzes for taps, errors and alerts. On by default.
  static bool vibrate = true;

  /// Seconds between automatic descriptions. 0 = off (the user taps to describe).
  static int describeEverySec = AppConfig.describeEvery.inSeconds;

  /// Security option, OFF by default: "Start the camera?" each time the app opens.
  static bool askBeforeStartingCamera = false;

  /// Family members listed in the profile may watch live sessions from the web.
  static bool letFamilyWatch = true;

  /// True after Tips and Options were done once (first-time screens).
  static bool setupDone = false;

  /// Vibration mode: how fast the Morse letters are (slow = easiest to feel).
  /// Chosen in Settings in step 6.3c; slow until then.
  static MorseSpeed morseSpeed = MorseSpeed.slow;

  /// The AI server's address for a real phone, e.g. "192.168.1.25" (step 6.10).
  /// Empty = the emulator address (AppConfig.defaultServerUrl).
  static String serverUrl = '';

  /// Keep one small picture with each saved description/alert/answer, so the
  /// session can be replayed on the web (step 6.13). OFF by default (privacy);
  /// pictures older than 7 days are deleted by themselves.
  static bool keepPictures = false;

  /// Record a "video" of each session: one small picture of EVERY photo
  /// (about every 2 s) with its boxes and sentence, played as a video on the
  /// web (step 6.13b). OFF by default; deleted after 7 days.
  static bool recordVideo = false;

  /// Talk to the app without pressing anything (step 6.14): "repeat",
  /// "speak Arabic", "where is the door?"... ON by default: the app is for
  /// blind users, who cannot look for buttons. Nothing is recorded or stored.
  static bool voiceControl = true;

  /// Stream the camera LIVE to the AI server with WebRTC (step 6.20b). The family can
  /// watch it on the server's live page, faces blurred by the server. Nothing is recorded.
  /// Off: the app only sends a photo every few seconds, as before.
  static bool liveVideo = true;

  /// Vibration mode = information also (or only) as Morse vibrations (step 6.3).
  static bool get vibrationMode => receiveBy != ReceiveBy.voice;

  /// False only when the user chose "Vibration" alone.
  static bool get speaks => receiveBy != ReceiveBy.vibration;

  /// The settings as saved in Firestore (docs/firebase-structure.md).
  static Map<String, Object> toMap() => {
        'language': language.name,
        'speed': speechSpeed.name,
        'receiveBy': receiveBy.name,
        'vibration': vibrationMode,
        'askMode': askMode.name,
        'detail': detail.name,
        'alerts': obstacleAlerts,
        'haptics': vibrate,
        'intervalSec': describeEverySec,
        'askBeforeStartingCamera': askBeforeStartingCamera,
        'letFamilyWatch': letFamilyWatch,
        'setupDone': setupDone,
        'morseSpeed': morseSpeed.name,
        'serverUrl': serverUrl,
        'keepPictures': keepPictures,
        'recordVideo': recordVideo,
        'voiceControl': voiceControl,
        'liveVideo': liveVideo,
      };

  /// Reads the settings saved in Firestore. Anything missing keeps its default.
  static void fromMap(Map<String, dynamic>? map) {
    if (map == null) return;
    language = _byName(AppLanguage.values, map['language'], language);
    speechSpeed = _byName(SpeechSpeed.values, map['speed'], speechSpeed);
    receiveBy = _byName(ReceiveBy.values, map['receiveBy'], receiveBy);
    askMode = _byName(AskMode.values, map['askMode'], askMode);
    detail = _byName(Detail.values, map['detail'], detail);
    obstacleAlerts = map['alerts'] as bool? ?? obstacleAlerts;
    vibrate = map['haptics'] as bool? ?? vibrate;
    final interval = map['intervalSec'];
    if (interval is int && interval >= 0) describeEverySec = interval;
    askBeforeStartingCamera = map['askBeforeStartingCamera'] as bool? ?? askBeforeStartingCamera;
    letFamilyWatch = map['letFamilyWatch'] as bool? ?? letFamilyWatch;
    setupDone = map['setupDone'] as bool? ?? setupDone;
    morseSpeed = _byName(MorseSpeed.values, map['morseSpeed'], morseSpeed);
    serverUrl = map['serverUrl'] as String? ?? serverUrl;
    keepPictures = map['keepPictures'] as bool? ?? keepPictures;
    recordVideo = map['recordVideo'] as bool? ?? recordVideo;
    voiceControl = map['voiceControl'] as bool? ?? voiceControl;
    liveVideo = map['liveVideo'] as bool? ?? liveVideo;
  }

  /// Back to the defaults (used after Sign out, so the next user starts clean).
  static void reset() {
    language = AppLanguage.en;
    speechSpeed = SpeechSpeed.normal;
    receiveBy = ReceiveBy.voice;
    askMode = AskMode.doubleTap;
    detail = Detail.short;
    obstacleAlerts = true;
    vibrate = true;
    describeEverySec = AppConfig.describeEvery.inSeconds;
    askBeforeStartingCamera = false;
    letFamilyWatch = true;
    setupDone = false;
    morseSpeed = MorseSpeed.slow;
    serverUrl = '';
    keepPictures = false;
    recordVideo = false;
    voiceControl = true;
    liveVideo = true;
  }

  static T _byName<T extends Enum>(List<T> values, Object? name, T fallback) {
    for (final v in values) {
      if (v.name == name) return v;
    }
    return fallback;
  }
}
