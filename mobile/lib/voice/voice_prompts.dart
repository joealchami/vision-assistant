/// Everything the app says out loud, in English, Arabic and French.
///
/// Each prompt has an ID shared with the AI server and the dashboard.
/// Text in {braces} is filled in with [VoicePrompts.get].
///
/// Example:
///   VoicePrompts.get(PromptId.watchingStarted, AppLanguage.fr, {'name': 'Mira'});
enum AppLanguage { en, ar, fr }

extension AppLanguageCode on AppLanguage {
  /// The code sent to the server (docs/api-contract.md): en, ar, fr.
  String get code => name;
}

class PromptId {
  PromptId._();

  // Sign in
  static const signinOpen = 'SIGNIN_OPEN';
  static const signinOk = 'SIGNIN_OK';
  static const signinFail = 'SIGNIN_FAIL';
  static const emailSigninOpen = 'EMAIL_SIGNIN_OPEN';
  static const accountCreated = 'ACCOUNT_CREATED';
  static const authMissingFields = 'AUTH_MISSING_FIELDS';
  static const authWrongPassword = 'AUTH_WRONG_PASSWORD';
  static const authEmailInUse = 'AUTH_EMAIL_IN_USE';
  static const authWeakPassword = 'AUTH_WEAK_PASSWORD';
  static const authBadEmail = 'AUTH_BAD_EMAIL';
  static const authTooMany = 'AUTH_TOO_MANY';
  static const googleCancelled = 'GOOGLE_CANCELLED';
  static const authUseEmail = 'AUTH_USE_EMAIL';

  // Tips and options (first time only)
  static const tipsOpen = 'TIPS_OPEN';
  static const optionsOpen = 'OPTIONS_OPEN';
  static const optionSelected = 'OPTION_SELECTED';
  static const optionsDone = 'OPTIONS_DONE';

  // Live screen
  static const liveStart = 'LIVE_START';
  static const nothingClear = 'NOTHING_CLEAR';
  static const tooDark = 'TOO_DARK';
  static const blurry = 'BLURRY';
  static const repeat = 'REPEAT';
  static const listening = 'LISTENING';
  static const waiting = 'WAITING';
  static const notUnderstood = 'NOT_UNDERSTOOD';
  static const unsupportedLanguage = 'UNSUPPORTED_LANGUAGE';

  // Alerts
  static const alertStop = 'ALERT_STOP';
  static const alertCareful = 'ALERT_CAREFUL';
  static const alertClear = 'ALERT_CLEAR';

  // Live watching (family on the web dashboard)
  static const watchingStarted = 'WATCHING_STARTED';
  static const watchingStopped = 'WATCHING_STOPPED';
  static const sharingStopped = 'SHARING_STOPPED';

  // Vibration mode
  static const vibrationOn = 'VIBRATION_ON';
  static const vibrationOff = 'VIBRATION_OFF';

  // Connection and session
  static const offline = 'OFFLINE';
  static const online = 'ONLINE';
  static const serverError = 'SERVER_ERROR';
  static const sessionSaved = 'SESSION_SAVED';

  // Permissions (security)
  static const permissionExplain = 'PERMISSION_EXPLAIN';
  static const permissionBlocked = 'PERMISSION_BLOCKED';
  static const startCameraAsk = 'START_CAMERA_ASK';
  static const microphoneOff = 'MICROPHONE_OFF';

  // Settings
  static const settingsOpen = 'SETTINGS_OPEN';
  static const settingChanged = 'SETTING_CHANGED';
  static const signedOut = 'SIGNED_OUT';

  // Voice control (step 6.14)
  static const voiceLanguage = 'VOICE_LANGUAGE';
  static const voiceFaster = 'VOICE_FASTER';
  static const voiceSlower = 'VOICE_SLOWER';
  static const voicePaused = 'VOICE_PAUSED';
  static const voiceResumed = 'VOICE_RESUMED';
  static const voiceHelp = 'VOICE_HELP';
}

class VoicePrompts {
  VoicePrompts._();

  static const Map<String, Map<AppLanguage, String>> _prompts = {
    PromptId.signinOpen: {
      AppLanguage.en: 'Vision Assistant. Sign in to save your sessions. At the bottom: Continue with Google, and below it, Sign in with email.',
      AppLanguage.ar: 'المساعد البصري. سجّل الدخول لحفظ جلساتك. في أسفل الشاشة: المتابعة باستخدام Google، وتحته تسجيل الدخول بالبريد الإلكتروني.',
      AppLanguage.fr: 'Vision Assistant. Connectez-vous pour enregistrer vos sessions. En bas : Continuer avec Google, et en dessous, Se connecter par e-mail.',
    },
    PromptId.signinOk: {
      AppLanguage.en: 'Signed in.',
      AppLanguage.ar: 'تم تسجيل الدخول.',
      AppLanguage.fr: 'Connecté.',
    },
    PromptId.signinFail: {
      AppLanguage.en: 'Sign in did not work. Check your internet connection and try again.',
      AppLanguage.ar: 'لم يتم تسجيل الدخول. تحقّق من اتصالك بالإنترنت وحاول مرة أخرى.',
      AppLanguage.fr: 'La connexion a échoué. Vérifiez votre connexion Internet et réessayez.',
    },
    PromptId.emailSigninOpen: {
      AppLanguage.en: 'Sign in with email. Type your email, then your password. At the bottom: Sign in, and below it, Create a new account.',
      AppLanguage.ar: 'تسجيل الدخول بالبريد الإلكتروني. اكتب بريدك الإلكتروني ثم كلمة المرور. في الأسفل: تسجيل الدخول، وتحته إنشاء حساب جديد.',
      AppLanguage.fr: "Connexion par e-mail. Saisissez votre e-mail, puis votre mot de passe. En bas : Se connecter, et en dessous, Créer un compte.",
    },
    PromptId.accountCreated: {
      AppLanguage.en: 'Account created. You are signed in.',
      AppLanguage.ar: 'تم إنشاء الحساب. لقد سجّلت الدخول.',
      AppLanguage.fr: 'Compte créé. Vous êtes connecté.',
    },
    PromptId.authMissingFields: {
      AppLanguage.en: 'Please type your email and your password first.',
      AppLanguage.ar: 'يرجى كتابة بريدك الإلكتروني وكلمة المرور أولًا.',
      AppLanguage.fr: "Veuillez d'abord saisir votre e-mail et votre mot de passe.",
    },
    PromptId.authWrongPassword: {
      AppLanguage.en: 'The email or the password is not correct. Try again.',
      AppLanguage.ar: 'البريد الإلكتروني أو كلمة المرور غير صحيحة. حاول مرة أخرى.',
      AppLanguage.fr: "L'e-mail ou le mot de passe est incorrect. Réessayez.",
    },
    PromptId.authEmailInUse: {
      AppLanguage.en: 'An account already exists with this email. Tap Sign in instead.',
      AppLanguage.ar: 'يوجد حساب بهذا البريد الإلكتروني بالفعل. انقر على تسجيل الدخول بدلًا من ذلك.',
      AppLanguage.fr: 'Un compte existe déjà avec cet e-mail. Touchez plutôt Se connecter.',
    },
    PromptId.authWeakPassword: {
      AppLanguage.en: 'The password is too short. Use at least 6 characters.',
      AppLanguage.ar: 'كلمة المرور قصيرة جدًا. استخدم 6 أحرف على الأقل.',
      AppLanguage.fr: 'Le mot de passe est trop court. Utilisez au moins 6 caractères.',
    },
    PromptId.authBadEmail: {
      AppLanguage.en: 'This email address is not valid. Check it and try again.',
      AppLanguage.ar: 'عنوان البريد الإلكتروني غير صالح. تحقّق منه وحاول مرة أخرى.',
      AppLanguage.fr: "Cette adresse e-mail n'est pas valide. Vérifiez-la et réessayez.",
    },
    PromptId.authTooMany: {
      AppLanguage.en: 'Too many tries. Wait a few minutes, then try again.',
      AppLanguage.ar: 'محاولات كثيرة جدًا. انتظر بضع دقائق ثم حاول مرة أخرى.',
      AppLanguage.fr: 'Trop de tentatives. Attendez quelques minutes, puis réessayez.',
    },
    PromptId.googleCancelled: {
      AppLanguage.en: 'Google sign-in was cancelled. Tap Continue with Google to try again.',
      AppLanguage.ar: 'تم إلغاء تسجيل الدخول باستخدام Google. انقر على المتابعة باستخدام Google للمحاولة مرة أخرى.',
      AppLanguage.fr: 'La connexion avec Google a été annulée. Touchez Continuer avec Google pour réessayer.',
    },
    PromptId.authUseEmail: {
      AppLanguage.en: 'This email already has an account with a password. Tap Sign in with email instead.',
      AppLanguage.ar: 'هذا البريد الإلكتروني لديه حساب بكلمة مرور. انقر على تسجيل الدخول بالبريد الإلكتروني بدلًا من ذلك.',
      AppLanguage.fr: 'Cet e-mail a déjà un compte avec mot de passe. Touchez plutôt Se connecter par e-mail.',
    },
    PromptId.tipsOpen: {
      AppLanguage.en: 'Here are five tips. Tap anywhere to describe what is in front of you. Double-tap to ask a question. Shake the phone to repeat. If something is in your way, the phone vibrates and warns you. If you cannot hear, hold two fingers on the screen for 3 seconds to switch to vibration mode. Tap Next at the bottom to continue.',
      AppLanguage.ar: 'إليك خمس نصائح. انقر في أي مكان لوصف ما أمامك. انقر مرتين لطرح سؤال. هزّ الهاتف للتكرار. إذا كان هناك شيء في طريقك، يهتز الهاتف وينبّهك. إذا كنت لا تسمع، ضع إصبعين على الشاشة لمدة 3 ثوانٍ للانتقال إلى وضع الاهتزاز. انقر على "التالي" في أسفل الشاشة للمتابعة.',
      AppLanguage.fr: "Voici cinq conseils. Touchez l'écran n'importe où pour décrire ce qui est devant vous. Touchez deux fois pour poser une question. Secouez le téléphone pour répéter. Si quelque chose est sur votre chemin, le téléphone vibre et vous avertit. Si vous n'entendez pas, maintenez deux doigts sur l'écran pendant 3 secondes pour passer en mode vibration. Touchez Suivant en bas pour continuer.",
    },
    PromptId.optionsOpen: {
      AppLanguage.en: 'Choose your options. Each choice is read aloud. You can change them later in Settings.',
      AppLanguage.ar: 'اختر إعداداتك. يُقرأ كل خيار بصوت مرتفع. يمكنك تغييرها لاحقًا من الإعدادات.',
      AppLanguage.fr: 'Choisissez vos options. Chaque choix est lu à voix haute. Vous pourrez les modifier plus tard dans les Réglages.',
    },
    PromptId.optionSelected: {
      AppLanguage.en: '{option}, selected.',
      AppLanguage.ar: '{option}، تم الاختيار.',
      AppLanguage.fr: '{option}, sélectionné.',
    },
    PromptId.optionsDone: {
      AppLanguage.en: 'Opening the camera.',
      AppLanguage.ar: 'جارٍ فتح الكاميرا.',
      AppLanguage.fr: 'Ouverture de la caméra.',
    },
    PromptId.liveStart: {
      AppLanguage.en: 'Camera on. Point your phone forward.',
      AppLanguage.ar: 'الكاميرا تعمل. وجّه هاتفك إلى الأمام.',
      AppLanguage.fr: 'Caméra activée. Pointez votre téléphone vers l\'avant.',
    },
    PromptId.nothingClear: {
      AppLanguage.en: 'Nothing clear in front of you. Try moving the phone slowly.',
      AppLanguage.ar: 'لا يوجد شيء واضح أمامك. حاول تحريك الهاتف ببطء.',
      AppLanguage.fr: 'Rien de clair devant vous. Essayez de bouger le téléphone lentement.',
    },
    PromptId.tooDark: {
      AppLanguage.en: 'It is too dark to see. Try turning on a light.',
      AppLanguage.ar: 'المكان مظلم جدًا. حاول تشغيل الضوء.',
      AppLanguage.fr: 'Il fait trop sombre. Essayez d\'allumer la lumière.',
    },
    PromptId.blurry: {
      AppLanguage.en: 'The picture is blurry. Hold the phone still.',
      AppLanguage.ar: 'الصورة غير واضحة. ثبّت الهاتف.',
      AppLanguage.fr: 'L\'image est floue. Tenez le téléphone immobile.',
    },
    PromptId.repeat: {
      AppLanguage.en: 'Repeating. {text}',
      AppLanguage.ar: 'أكرّر: {text}',
      AppLanguage.fr: 'Je répète. {text}',
    },
    PromptId.listening: {
      AppLanguage.en: 'Listening.',
      AppLanguage.ar: 'أنا أستمع.',
      AppLanguage.fr: 'Je vous écoute.',
    },
    PromptId.waiting: {
      AppLanguage.en: 'One moment.',
      AppLanguage.ar: 'لحظة من فضلك.',
      AppLanguage.fr: 'Un instant.',
    },
    PromptId.notUnderstood: {
      AppLanguage.en: 'I did not catch that. Double-tap and ask again.',
      AppLanguage.ar: 'لم أفهم ذلك. انقر مرتين واسأل مرة أخرى.',
      AppLanguage.fr: 'Je n\'ai pas compris. Touchez deux fois et reposez votre question.',
    },
    PromptId.unsupportedLanguage: {
      AppLanguage.en: 'Please ask in English, Arabic or French.',
      AppLanguage.ar: 'يُرجى طرح سؤالك بالإنجليزية أو العربية أو الفرنسية.',
      AppLanguage.fr: 'Veuillez poser votre question en anglais, en arabe ou en français.',
    },
    PromptId.alertStop: {
      AppLanguage.en: 'Stop. {hazard}, about {distance} meters ahead.',
      AppLanguage.ar: 'توقّف. {hazard} أمامك على بعد {distance} متر تقريبًا.',
      AppLanguage.fr: 'Arrêtez-vous. {hazard}, à environ {distance} mètres devant vous.',
    },
    PromptId.alertCareful: {
      AppLanguage.en: 'Careful. {object} in your path, about {distance} meters.',
      AppLanguage.ar: 'انتبه. يوجد {object} في طريقك على بعد {distance} متر تقريبًا.',
      AppLanguage.fr: 'Attention. {object} sur votre chemin, à environ {distance} mètres.',
    },
    PromptId.alertClear: {
      AppLanguage.en: 'Path clear.',
      AppLanguage.ar: 'الطريق آمن.',
      AppLanguage.fr: 'Le chemin est libre.',
    },
    PromptId.watchingStarted: {
      AppLanguage.en: '{name} started watching your session.',
      AppLanguage.ar: '{name} بدأ بمشاهدة جلستك.',
      AppLanguage.fr: '{name} regarde maintenant votre session.',
    },
    PromptId.watchingStopped: {
      AppLanguage.en: '{name} stopped watching.',
      AppLanguage.ar: '{name} توقّف عن المشاهدة.',
      AppLanguage.fr: '{name} a arrêté de regarder.',
    },
    PromptId.sharingStopped: {
      AppLanguage.en: 'Live sharing stopped.',
      AppLanguage.ar: 'تم إيقاف المشاركة المباشرة.',
      AppLanguage.fr: 'Le partage en direct est arrêté.',
    },
    PromptId.vibrationOn: {
      AppLanguage.en: 'Vibration mode on.',
      AppLanguage.ar: 'تم تشغيل وضع الاهتزاز.',
      AppLanguage.fr: 'Mode vibration activé.',
    },
    PromptId.vibrationOff: {
      AppLanguage.en: 'Vibration mode off.',
      AppLanguage.ar: 'تم إيقاف وضع الاهتزاز.',
      AppLanguage.fr: 'Mode vibration désactivé.',
    },
    PromptId.offline: {
      AppLanguage.en: 'No internet connection. Describing is paused.',
      AppLanguage.ar: 'لا يوجد اتصال بالإنترنت. تم إيقاف الوصف مؤقتًا.',
      AppLanguage.fr: 'Pas de connexion Internet. La description est en pause.',
    },
    PromptId.online: {
      AppLanguage.en: 'Connected again.',
      AppLanguage.ar: 'تم الاتصال مجددًا.',
      AppLanguage.fr: 'Connexion rétablie.',
    },
    PromptId.serverError: {
      AppLanguage.en: 'The assistant is not responding. Trying again.',
      AppLanguage.ar: 'المساعد لا يستجيب. جارٍ المحاولة مرة أخرى.',
      AppLanguage.fr: 'L\'assistant ne répond pas. Nouvel essai.',
    },
    PromptId.sessionSaved: {
      AppLanguage.en: 'Session saved.',
      AppLanguage.ar: 'تم حفظ الجلسة.',
      AppLanguage.fr: 'Session enregistrée.',
    },
    PromptId.permissionExplain: {
      AppLanguage.en: 'Your permission first. Vision Assistant needs the camera to see what is in front of you, and the microphone to hear your questions. Photos are only used to describe the scene and are saved in your private history. Tap Allow at the bottom to continue.',
      AppLanguage.ar: 'إذنك أولًا. يحتاج المساعد البصري إلى الكاميرا لرؤية ما أمامك، وإلى الميكروفون لسماع أسئلتك. تُستخدم الصور فقط لوصف المشهد وتُحفظ في سجلّك الخاص. انقر على "السماح" في الأسفل للمتابعة.',
      AppLanguage.fr: "Votre permission d'abord. Vision Assistant a besoin de la caméra pour voir ce qui est devant vous, et du micro pour entendre vos questions. Les photos servent uniquement à décrire la scène et sont enregistrées dans votre historique privé. Touchez Autoriser en bas pour continuer.",
    },
    PromptId.permissionBlocked: {
      AppLanguage.en: 'The camera is turned off for this app. Tap Open phone settings at the bottom, then turn on Camera. Then come back to the app.',
      AppLanguage.ar: 'الكاميرا متوقفة لهذا التطبيق. انقر على "فتح إعدادات الهاتف" في الأسفل، ثم شغّل الكاميرا، ثم عُد إلى التطبيق.',
      AppLanguage.fr: "La caméra est désactivée pour cette application. Touchez Ouvrir les réglages du téléphone en bas, puis activez la caméra. Revenez ensuite dans l'application.",
    },
    PromptId.startCameraAsk: {
      AppLanguage.en: 'Start the camera? Say start, or tap anywhere on the screen.',
      AppLanguage.ar: 'بدك تشغّل الكاميرا؟ قول يلا، أو اكبس بأي مكان على الشاشة.',
      AppLanguage.fr: "Démarrer la caméra ? Dites démarre, ou touchez l'écran n'importe où.",
    },
    PromptId.microphoneOff: {
      AppLanguage.en: 'The microphone is off, so questions by voice are not available. You can turn it on in the phone settings.',
      AppLanguage.ar: 'الميكروفون متوقف، لذلك لا يمكن طرح الأسئلة بالصوت. يمكنك تشغيله من إعدادات الهاتف.',
      AppLanguage.fr: 'Le micro est désactivé, les questions à voix haute ne sont donc pas disponibles. Vous pouvez l\'activer dans les réglages du téléphone.',
    },
    PromptId.settingsOpen: {
      AppLanguage.en: 'Settings.',
      AppLanguage.ar: 'الإعدادات.',
      AppLanguage.fr: 'Réglages.',
    },
    PromptId.settingChanged: {
      AppLanguage.en: '{setting}, {value}.',
      AppLanguage.ar: '{setting}: {value}.',
      AppLanguage.fr: '{setting}, {value}.',
    },
    PromptId.signedOut: {
      AppLanguage.en: 'Signed out.',
      AppLanguage.ar: 'تم تسجيل الخروج.',
      AppLanguage.fr: 'Déconnecté.',
    },
    PromptId.voiceLanguage: {
      AppLanguage.en: 'OK, I will speak English with you.',
      AppLanguage.ar: 'حاضر، رح احكي معك بالعربي.',
      AppLanguage.fr: 'D\'accord, je vous parle en français.',
    },
    PromptId.voiceFaster: {
      AppLanguage.en: 'I will speak faster.',
      AppLanguage.ar: 'رح احكي أسرع.',
      AppLanguage.fr: 'Je parle plus vite.',
    },
    PromptId.voiceSlower: {
      AppLanguage.en: 'I will speak slower.',
      AppLanguage.ar: 'رح احكي على مهل.',
      AppLanguage.fr: 'Je parle plus lentement.',
    },
    PromptId.voicePaused: {
      AppLanguage.en: 'Paused. Say start to continue.',
      AppLanguage.ar: 'وقّفت. قول يلا لكمّل.',
      AppLanguage.fr: 'En pause. Dites démarre pour continuer.',
    },
    PromptId.voiceResumed: {
      AppLanguage.en: 'Camera on.',
      AppLanguage.ar: 'رجعت الكاميرا.',
      AppLanguage.fr: 'Caméra activée.',
    },
    PromptId.voiceHelp: {
      AppLanguage.en: 'You can say: what is in front of me, where is the door, repeat, faster, slower, '
          'speak Arabic, settings, or stop. You can also ask any question.',
      AppLanguage.ar: 'فيك تقول: شو في قدامي، وين الباب، عيد، أسرع، شوي شوي، حاكيني انكليزي، '
          'الإعدادات، أو وقّف. وفيك تسأل أي سؤال.',
      AppLanguage.fr: 'Vous pouvez dire : qu\'est-ce qu\'il y a devant moi, où est la porte, répète, '
          'plus vite, moins vite, parle anglais, réglages ou arrête. Vous pouvez aussi poser une question.',
    },
  };

  /// Returns the prompt text in [lang], with {placeholders} filled from [values].
  /// Falls back to English, then to the ID itself, so a missing line is easy to spot.
  static String get(String id, AppLanguage lang, [Map<String, String> values = const {}]) {
    var text = _prompts[id]?[lang] ?? _prompts[id]?[AppLanguage.en] ?? id;
    values.forEach((key, value) {
      text = text.replaceAll('{$key}', value);
    });
    return text;
  }
}
