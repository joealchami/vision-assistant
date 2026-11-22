"""Step 6.14: voice control. What the user SAYS to the app, without pressing anything.

The phone records only when someone speaks and sends it to /command. This file decides
what was meant, in English, French and Arabic (also Lebanese):

  start_camera   "start"          "يلا" "افتح الكاميرا"        "démarre"
  stop_camera    "stop"           "وقف" "سكر الكاميرا"         "arrête"
  repeat         "repeat"         "عيد" "شو قلت"               "répète"
  open_settings  "settings"       "الاعدادات"                  "réglages"
  close_settings "back"           "رجوع" "ارجع"                "retour"
  set_language   "speak Arabic"   "حاكيني انكليزي"             "parle français"   (value: en / ar / fr)
  faster/slower  "faster"         "اسرع" / "شوي شوي"           "plus vite" / "moins vite"
  help           "help"           "ساعدني" "شو فيني قول"       "aide"

Anything that is a question ("where is the door?") is answered with the photo, like /ask.
Anything else (people talking nearby) is "none": the app ignores it.
"""
from asker import normalize

# Order matters: the first match wins (a language word beats everything).
LANGUAGE_WORDS = {
    "ar": ["arabic", "عربي", "بالعربي", "العربيه", "عربيه", "arabe"],
    "en": ["english", "انكليزي", "انجليزي", "انغليزي", "بالانكليزي", "انكليزيه", "anglais"],
    "fr": ["french", "فرنسي", "بالفرنسي", "فرنساوي", "français", "francais"],
}

COMMANDS = [
    ("faster", ["faster", "speed up", "quicker", "talk faster", "اسرع", "أسرع", "بسرعه", "بسرعة", "عجل",
                "plus vite", "accélère", "accelere", "plus rapide"]),
    ("slower", ["slower", "slow down", "too fast", "شوي شوي", "ابطا", "أبطأ", "على مهل", "عمهل", "بشويش",
                "plus lentement", "moins vite", "ralentis", "trop vite"]),
    ("open_settings", ["settings", "setting", "options", "اعدادات", "إعدادات", "الاعدادات", "الإعدادات",
                       "réglages", "reglages", "paramètres", "parametres"]),
    ("close_settings", ["go back", "back", "close settings", "رجوع", "ارجع", "رجعني", "retour", "reviens"]),
    ("repeat", ["repeat", "say again", "say it again", "again", "what did you say",
                "عيد", "عيدها", "عيدلي", "كرر", "شو قلت", "شو قلتلي",
                "répète", "repete", "répéter", "encore", "tu as dit quoi"]),
    ("stop_camera", ["stop", "pause", "be quiet", "quiet", "shut up",
                     "وقف", "اوقف", "سكت", "اسكت", "سكر الكاميرا", "طفي",
                     "arrête", "arrete", "stop", "tais-toi", "silence"]),
    ("start_camera", ["start", "open the camera", "open camera", "turn on the camera", "continue",
                      "يلا", "ابدا", "ابدأ", "افتح", "فتح", "شغل", "كمل",
                      "démarre", "demarre", "commence", "ouvre", "continue", "vas-y"]),
    ("help", ["help", "what can i say", "what can you do", "ساعدني", "مساعده", "مساعدة", "شو فيني قول",
              "شو بتعمل", "aide", "aidez", "qu'est-ce que je peux dire"]),
]


def _has(text: str, words) -> bool:
    """Whole words only: "go" must not match inside "google", "بس" not inside "بسرعه"."""
    padded = f" {text} "
    return any(f" {normalize(w).strip()} " in padded for w in words)


def understand_command(text: str):
    """-> (intent, value) or (None, None) when it is not a command."""
    t = " ".join(normalize(text).split())
    for code, words in LANGUAGE_WORDS.items():
        if _has(t, words):
            return "set_language", code
    for intent, words in COMMANDS:
        if _has(t, words):
            return intent, None
    return None, None
