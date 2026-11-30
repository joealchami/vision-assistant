"""Step 4.6 B: understand the user's spoken question and build the answer for /ask.

Four kinds of questions, in English, French and Arabic (also Lebanese):
  sign     "What does the sign say?"   "شو مكتوب؟"         "Qu'est-ce qui est écrit ?"
  where    "Where is the door?"        "وين الباب؟"        "Où est la porte ?"
  safe     "Can I walk?"               "فيني امشي؟"        "Je peux avancer ?"
  describe "What is in front of me?"   "شو في قدامي؟"      "Qu'est-ce qu'il y a devant moi ?"
"""
import re

import detector

# Words that tell us what kind of question it is (all lowercase, Arabic without "ال" and diacritics)
INTENTS = {
    "sign": ["say", "says", "written", "write", "read", "sign", "text",
             "مكتوب", "مكتوبه", "اقرا", "اقرأ", "قرا",
             "اكرا", "اكرأ", "كرا",                      # Whisper often hears ق as ك
             "لافته", "يافطه", "لوحه", "كتابه",
             "écrit", "ecrit", "lire", "lis", "panneau", "affiche"],
    "read": ["paper", "page", "menu", "label", "letter", "book", "card", "receipt", "sheet",
             "ورقه", "ورقة", "ورق", "وراق", "منيو", "لائحه", "كتاب", "رساله", "بطاقه",
             "فاتوره", "صفحه", "بطاقت", "كرت",
             "papier", "page", "menu", "carte", "lettre", "livre", "étiquette", "etiquette", "reçu"],
    "people": ["how many", "anyone", "any one", "someone", "somebody", "people", "person",
               "كم", "حدا", "حد", "شخص", "اشخاص", "ناس", "اشخاصه",
               "combien", "quelqu", "personne", "personnes", "monde"],
    "far": ["how far", "how close", "distance", "far from me",
            "بعيد", "قريب", "بعد", "مسافه", "كم متر",
            "loin", "distance", "près", "pres", "combien de metres", "combien de mètres"],
    # Step 4.5c: nav_v2 tells a closed door from an open one, so this question can be answered.
    "door_state": ["open", "opened", "closed", "shut", "ajar",
                   "مفتوح", "مفتوحه", "فاتح", "فتحان", "مسكر", "مسكره", "مغلق", "مقفل", "مبلوع",
                   "ouverte", "ouvert", "fermee", "ferme", "entrouverte"],
    "where": ["where", "وين", "اين", "أين", "فين", "où", "ou est", "ou se"],
    "safe": ["safe", "can i walk", "can i go", "walk", "clear", "danger",
             "امشي", "فيني", "فيي", "امان", "آمن", "خطر",
             "sûr", "sur", "avancer", "marcher", "passer", "danger"],
    "describe": ["what", "front", "around", "see", "describe", "there",
                 "شو", "ماذا", "قدامي", "قدام", "حولي", "شايف", "صف",
                 "quoi", "devant", "autour", "vois", "décris", "decris", "qu'est"],
}

# Words for each of our classes, in the three languages (Arabic without "ال")
OBJECT_WORDS = {
    "door": ["door", "باب", "porte"],
    "stairs": ["stairs", "stair", "steps", "درج", "سلم", "escalier", "marches"],
    "chair": ["chair", "seat", "كرسي", "chaise"],
    "table": ["table", "desk", "طاوله", "طاولة", "ميز", "bureau"],
    "person": ["person", "people", "someone", "man", "woman", "شخص", "حدا", "رجل", "امراه", "personne", "quelqu"],
    "car": ["car", "سياره", "سيارة", "voiture"],
    "bus": ["bus", "باص"],
    "truck": ["truck", "شاحنه", "kamion", "camion"],
    "motorcycle": ["motorcycle", "motorbike", "موتو", "دراجه ناريه", "moto"],
    "bicycle": ["bicycle", "bike", "بسكليت", "دراجه", "vélo", "velo"],
    "pole": ["pole", "post", "عمود", "poteau"],
    "tree": ["tree", "شجره", "شجرة", "arbre"],
    "bench": ["bench", "مقعد", "banc"],
    "bin": ["bin", "trash", "garbage", "زباله", "حاويه", "poubelle"],
    "traffic light": ["traffic light", "light", "اشاره", "إشارة", "feu"],
    "cone": ["cone", "مخروط", "cône", "cone"],
    "couch": ["couch", "sofa", "كنبه", "كنباي", "canapé", "canape"],
    "sign": ["sign", "لافته", "يافطه", "panneau"],
}

# Step 4.5c: "is the door open or closed?"
DOOR_STATE = {
    "door":           {"en": "The door is closed", "ar": "الباب مسكّر", "fr": "La porte est fermée"},
    "door-open":      {"en": "The door is open", "ar": "الباب مفتوح", "fr": "La porte est ouverte"},
    "door-half-open": {"en": "The door is half open", "ar": "الباب نص مفتوح",
                       "fr": "La porte est entrouverte"},
}

# "The door is on your right, about 3 meters."
WHERE_SHORT = {
    "en": {"center": "in front of you", "left": "on your left", "right": "on your right"},
    "ar": {"center": "قدّامك", "left": "على يسارك", "right": "على يمينك"},
    "fr": {"center": "devant vous", "left": "à votre gauche", "right": "à votre droite"},
}
FOUND = {"en": "{thing} {verb} {where}{dist}.",
         "ar": "{thing} {where}{dist}.",
         "fr": "{thing} est {where}{dist}."}

# Step 4.16: following up on the question before ("and how far?", "and the chair?").
HOW_FAR = {"en": "{thing} is {d}.", "ar": "{thing} {d}.", "fr": "{thing} est {d}."}
NO_DISTANCE = {"en": "I can't tell how far it is.",
               "ar": "ما قدرت عرف المسافة.",
               "fr": "Je n'arrive pas à estimer la distance."}
NOTHING_BEFORE = {"en": "Ask me about something first, for example: where is the door.",
                  "ar": "اسألني عن شي أول، مثلاً: وين الباب.",
                  "fr": "Demandez-moi d'abord quelque chose, par exemple : où est la porte."}

# Step 4.15: how to reach it. "3 metres" means little without sight; steps do.
# Left/centre/right is also too wide, so the exact side of the box is used.
STEP = 0.75                                  # one step of an adult, in metres
STRAIGHT = 0.08                              # this close to the middle = straight ahead
SLIGHTLY = 0.22                              # ... and up to here = slightly to one side
TOWARDS = {
    "straight": {"en": "straight ahead", "ar": "قدّامك دغري", "fr": "droit devant vous"},
    "slightly left": {"en": "slightly to your left", "ar": "شوي على يسارك",
                      "fr": "un peu sur votre gauche"},
    "slightly right": {"en": "slightly to your right", "ar": "شوي على يمينك",
                       "fr": "un peu sur votre droite"},
    "left": {"en": "on your left", "ar": "على يسارك", "fr": "sur votre gauche"},
    "right": {"en": "on your right", "ar": "على يمينك", "fr": "sur votre droite"},
}
STEPS = {"en": ", about {} steps", "ar": "، حوالي {} خطوات", "fr": ", à environ {} pas"}
ONE_STEP = {"en": ", about one step", "ar": "، خطوة وحدة", "fr": ", à environ un pas"}
FOUND_DIST = {"en": ", about {} meters", "ar": "، على بعد {} متر تقريبًا", "fr": ", à environ {} mètres"}
NOT_FOUND = {"en": "I don't see {thing} right now. Turn slowly and ask again.",
             "ar": "ما عم شوف {thing} هلّق. لفّ شوي شوي واسأل مرّة تانية.",
             "fr": "Je ne vois pas de {thing} pour l'instant. Tournez lentement et redemandez."}
NO_SIGN = {"en": "I don't see a sign right now.",
           "ar": "ما عم شوف يافطة هلّق.",
           "fr": "Je ne vois pas de panneau pour l'instant."}
SIGN_UNREADABLE = {"en": "There is a sign, but I can't read it. Try getting a bit closer.",
                   "ar": "في يافطة، بس ما قدرت اقراها. قرّب شوي.",
                   "fr": "Il y a un panneau, mais je ne peux pas le lire. Approchez-vous un peu."}
SIGN_SAYS = {"en": "The sign says: {}.", "ar": "مكتوب على اليافطة: {}.", "fr": "Le panneau indique : {}."}
# Step 4.8: the sign is not in the photo any more, but we remember the last one we read.
LAST_SIGN = {"en": "I don't see a sign right now. The last sign I read, {ago}, said: {text}.",
             "ar": "ما عم شوف يافطة هلّق. آخر يافطة قريتها {ago} كان مكتوب عليها: {text}.",
             "fr": "Je ne vois pas de panneau pour l'instant. Le dernier panneau lu, {ago}, disait : {text}."}
AGO_NOW = {"en": "just now", "ar": "من شوي", "fr": "à l'instant"}
AGO_MIN = {"en": "{} minutes ago", "ar": "من {} دقايق", "fr": "il y a {} minutes"}
AGO_ONE = {"en": "a minute ago", "ar": "من دقيقة", "fr": "il y a une minute"}
# Step 4.13: reading a paper, a menu or a label the user is holding.
TEXT_SAYS = {"en": "It says: {}.", "ar": "مكتوب: {}.", "fr": "C'est écrit : {}."}
NOTHING_TO_READ = {
    "en": "I can't read anything. Hold the paper flat, about 30 centimetres away.",
    "ar": "ما قدرت اقرا شي. ثبّت الورقة قدّامك، على بعد حوالي 30 سنتم.",
    "fr": "Je n'arrive à rien lire. Tenez le papier à plat, à environ 30 centimètres.",
}

# Step 4.14: who is around. "person" is one of our 18 classes, so YOLO already finds them.
NOBODY = {"en": "There is nobody in front of you.",
          "ar": "ما في حدا قدّامك.",
          "fr": "Il n'y a personne devant vous."}
ONE_PERSON = {"en": "There is one person {where}{dist}.",
              "ar": "في شخص {where}{dist}.",
              "fr": "Il y a une personne {where}{dist}."}
SOME_PEOPLE = {"en": "There are {count} people: {where}.",
               "ar": "في {count}: {where}.",
               "fr": "Il y a {count} personnes : {where}."}
HOW_MANY_AR = {1: "واحد", 2: "شخصين"}   # Arabic says "one" and "two people" in one word
GROUP = {"en": "{n} {where}", "ar": "{n} {where}", "fr": "{n} {where}"}

# Step 6.17: never say that the way is "clear" or "safe" (the doctor's PDF): say what is NOT seen.
CLEAR = {"en": "I don't see anything in front of you, but I can miss things. Keep using your cane.",
         "ar": "ما عم شوف شي قدّامك، بس فيني غلط. ضلّ استعمل العصا.",
         "fr": "Je ne vois rien devant vous, mais je peux me tromper. Gardez votre canne."}
# Step 6.17: "says I'm not sure when the evidence is weak" (the doctor's PDF).
UNSURE = {"en": "I'm not sure, but ", "ar": "مش متأكّد، بس ", "fr": "Je n'en suis pas sûr, mais "}
SURE = 0.5   # YOLO confidence under this, or an object only remembered = weak evidence
NO_SPEECH = {"en": "I didn't hear a question. Double-tap and ask again.",
             "ar": "ما سمعت سؤال. دقّ مرّتين واسأل مرّة تانية.",
             "fr": "Je n'ai pas entendu de question. Touchez deux fois et redemandez."}
NOT_UNDERSTOOD = {"en": "I didn't understand. You can ask: what is in front of me, where is the door, "
                        "what does the sign say, or can I walk.",
                  "ar": "ما فهمت. فيك تسأل: شو في قدّامي، وين الباب، شو مكتوب، أو فيني امشي.",
                  "fr": "Je n'ai pas compris. Vous pouvez demander : qu'est-ce qu'il y a devant moi, "
                        "où est la porte, qu'est-ce qui est écrit, ou je peux avancer."}


def normalize(text: str) -> str:
    """Lowercase, no Arabic diacritics, ة→ه, أ/إ/آ→ا, and 'ال' removed at the start of words."""
    t = text.lower()
    t = re.sub(r"[\u064B-\u0652]", "", t)                 # Arabic diacritics
    t = t.replace("ة", "ه").replace("أ", "ا").replace("إ", "ا").replace("آ", "ا")
    t = re.sub(r"(^|\s)ال", r"\1", t)                      # "الباب" -> "باب"
    return re.sub(r"[؟?!.,،]", " ", t)


def has_word(text: str, words) -> bool:
    return any(w in text for w in words)


def understand(question: str):
    """-> (intent, object name or None). intent: sign, where, safe, describe or None."""
    q = f" {normalize(question)} "
    wanted = next((name for name, words in OBJECT_WORDS.items()
                   if has_word(q, [normalize(w) for w in words])), None)
    if has_word(q, [normalize(w) for w in INTENTS["read"]]):
        return "read", None                 # a paper, a menu, a label: read the whole photo
    if has_word(q, [normalize(w) for w in INTENTS["sign"]]):
        return "sign", None
    # Step 4.5c: "is the door open?" - only when a door is actually named.
    if wanted == "door" and has_word(q, [normalize(w) for w in INTENTS["door_state"]]):
        return "door_state", "door"
    # "safe" first: "فيني امشي" (can I walk) contains "فين" (where), and it is a safe question.
    if has_word(q, [normalize(w) for w in INTENTS["safe"]]):
        return "safe", None
    if has_word(q, [normalize(w) for w in INTENTS["where"]]):
        return ("where", wanted) if wanted else ("describe", None)
    # "far" before "people": "كم بعيد" (how far) also contains "كم" (how many).
    if has_word(q, [normalize(w) for w in INTENTS["far"]]):
        return "far", wanted                    # step 4.16: "and how far?"
    if has_word(q, [normalize(w) for w in INTENTS["people"]]):
        return "people", None                   # step 4.14
    if wanted and len(q.split()) <= 3:
        return "where", wanted                  # step 4.16: just a name, "and the chair?"
    if has_word(q, [normalize(w) for w in INTENTS["describe"]]) or wanted:
        return "describe", None
    return None, None


def matching(objects, wanted):
    """Step 4.5c: asking for "the door" also means an open or a half-open one."""
    if wanted == "door":
        return [o for o in objects if o["name"].startswith("door")]
    return [o for o in objects if o["name"] == wanted]


def towards(box):
    """Where to turn, from the middle of the object's box: -0.5 is the far left."""
    middle = (box[0] + box[2]) / 2 - 0.5
    if abs(middle) < STRAIGHT:
        return "straight"
    side = "left" if middle < 0 else "right"
    return f"slightly {side}" if abs(middle) < SLIGHTLY else side


def in_steps(metres, lang):
    """3 metres -> ", about 4 steps". Nothing when we have no distance."""
    if metres is None:
        return ""
    steps = max(1, round(metres / STEP))
    return ONE_STEP[lang] if steps == 1 else STEPS[lang].format(steps)


def the(name: str, lang: str) -> str:
    """'the door' / 'الباب' / 'la porte' (capitalized for the start of a sentence)."""
    one = detector.ONE[lang][name]
    if lang == "en":
        word = re.sub(r"^(a|an) ", "", one)
        return f"The {word}"
    if lang == "ar":
        return "ال" + one
    if one.startswith("une "):
        word = one[4:]
        return ("L'" if word[0] in "aeiouéh" else "La ") + word
    word = one[3:] if one.startswith("un ") else one
    return ("L'" if word[0] in "aeiouéh" else "Le ") + word


def ago(seconds: float, lang: str) -> str:
    """'just now', 'a minute ago', '5 minutes ago' in the three languages."""
    minutes = int(seconds // 60)
    if minutes < 1:
        return AGO_NOW[lang]
    if minutes == 1:
        return AGO_ONE[lang]
    return AGO_MIN[lang].format(minutes)


def count_people(number, lang):
    """1 -> "one person" / "شخص"; 2 -> "شخصين"; 5 -> "5 people" / "5 أشخاص"."""
    if lang == "ar":
        return HOW_MANY_AR.get(number) or f"{number} أشخاص"
    return str(number)


def people_answer(people, lang):
    """How many people, and where they are."""
    if not people:
        return NOBODY[lang]

    if len(people) == 1:
        one = people[0]
        dist = ""
        if one["distance_m"] is not None:
            dist = detector.SEP[lang] + detector.distance_text(one["distance_m"], lang)
        return ONE_PERSON[lang].format(where=WHERE_SHORT[lang][one["position"]], dist=dist)

    # Several: group them by left / center / right, nearest side first.
    groups = []
    for place in ("center", "left", "right"):
        here = [o for o in people if o["position"] == place]
        if here:
            groups.append(GROUP[lang].format(n=count_people(len(here), lang),
                                             where=WHERE_SHORT[lang][place]))
    return SOME_PEOPLE[lang].format(count=count_people(len(people), lang),
                                    where=detector.AND[lang].join(groups))


def weak(objects) -> bool:
    """Weak evidence: YOLO is under 50% sure, or the object is only remembered
    from an earlier photo (step 7.3), not seen in this one."""
    return any(o.get("confidence", 1) < SURE or o.get("remembered") for o in objects)


def unsure(text: str, lang: str) -> str:
    """'The door is on your left.' -> "I'm not sure, but the door is on your left." """
    if lang in ("en", "fr") and text:
        text = text[0].lower() + text[1:]
    return UNSURE[lang] + text


def answer(intent, wanted, objects, alert, sign_text, lang, remembered=None, page_text=None):
    text = _answer(intent, wanted, objects, alert, sign_text, lang, remembered, page_text)
    lang = lang if lang in NOT_UNDERSTOOD else "en"
    # Step 6.17: about one object (where / how far / who), say when the evidence is weak.
    if intent in ("where", "far") and wanted:
        about = [o for o in objects if o["name"] == wanted]
        if about and weak([min(about, key=lambda o: o["distance_m"] if o["distance_m"] is not None else 99)]):
            return unsure(text, lang)
    if intent == "people" and weak([o for o in objects if o["name"] == "person"]):
        return unsure(text, lang)
    if intent == "describe" and objects and all(
            o.get("confidence", 1) < SURE or o.get("remembered") for o in objects):
        return unsure(text, lang)     # everything it describes is uncertain
    return text


def _answer(intent, wanted, objects, alert, sign_text, lang, remembered=None, page_text=None):
    """Build the spoken answer from what YOLO, depth and OCR saw.
    remembered: (text, seconds ago) of the last sign read, when no sign is in the photo (4.8)."""
    lang = lang if lang in NOT_UNDERSTOOD else "en"

    if intent == "read":                    # step 4.13
        return TEXT_SAYS[lang].format(page_text) if page_text else NOTHING_TO_READ[lang]

    if intent == "sign":
        signs = [o for o in objects if o["name"] == "sign"]
        if not signs:
            if remembered:
                text, seconds = remembered
                return LAST_SIGN[lang].format(ago=ago(seconds, lang), text=text)
            return NO_SIGN[lang]
        return SIGN_SAYS[lang].format(sign_text) if sign_text else SIGN_UNREADABLE[lang]

    if intent == "where":
        found = matching(objects, wanted)
        if not found:
            if lang == "fr":
                thing = detector.NAMES["fr"][wanted][0]
            else:
                thing = detector.ONE[lang][wanted]
            return NOT_FOUND[lang].format(thing=thing)
        nearest = min(found, key=lambda o: o["distance_m"] if o["distance_m"] is not None else 99)
        # Step 4.15: the exact side, and the distance in steps instead of metres.
        where = TOWARDS[towards(nearest["box"])][lang]
        dist = in_steps(nearest["distance_m"], lang)
        verb = "are" if wanted in ("stairs", "person") and lang == "en" and wanted == "stairs" else "is"
        return FOUND[lang].format(thing=the(wanted, lang), verb=verb, where=where, dist=dist)

    if intent == "far":                     # step 4.16
        if not wanted:
            return NOTHING_BEFORE[lang]
        found = matching(objects, wanted)
        if not found:
            thing = detector.NAMES["fr"][wanted][0] if lang == "fr" else detector.ONE[lang][wanted]
            return NOT_FOUND[lang].format(thing=thing)
        nearest = min(found, key=lambda o: o["distance_m"] if o["distance_m"] is not None else 99)
        if nearest["distance_m"] is None:
            return NO_DISTANCE[lang]
        return HOW_FAR[lang].format(thing=the(wanted, lang),
                                    d=detector.distance_text(nearest["distance_m"], lang))

    if intent == "door_state":              # step 4.5c
        doors = matching(objects, "door")
        if not doors:
            thing = detector.NAMES["fr"]["door"][0] if lang == "fr" else detector.ONE[lang]["door"]
            return NOT_FOUND[lang].format(thing=thing)
        near = min(doors, key=lambda o: o["distance_m"] if o["distance_m"] is not None else 99)
        return DOOR_STATE[near["name"]][lang] + in_steps(near["distance_m"], lang) + "."

    if intent == "people":                  # step 4.14
        return people_answer([o for o in objects if o["name"] == "person"], lang)

    if intent == "safe":
        return alert["text"] if alert else CLEAR[lang]

    # describe
    text = detector.build_text(objects, lang)
    return f"{alert['text']} {text}" if alert else text