"""
Step 6.20d: the VLM (SmolVLM) only understands and writes English. So that it also answers in
Arabic and French (the app's other languages):

  question:  Whisper TRANSLATES the spoken question to English (listener.translate_to_english)
  answer:    English -> the user's language, here:
               1. our own sentences (open/closed, yes/no, "I'm not sure"): exact, written by us
               2. one word (a colour, an object we know): our small dictionary
               3. anything else: a small translation model (MarianMT, Helsinki-NLP opus-mt,
                  runs on the CPU in ~0.2 s), if it is installed and loaded
               4. else the English answer (better than nothing)

Needs for step 3:  python -m pip install sentencepiece
"""
import os
import re
import threading

MODELS = {"fr": "Helsinki-NLP/opus-mt-en-fr", "ar": "Helsinki-NLP/opus-mt-en-ar"}
PREFIX = {"ar": ">>ara<< "}      # opus-mt-en-ar writes several Arabics: ask for standard Arabic

_models = {}                     # language -> (tokenizer, model)
_lock = threading.Lock()
_state = "not loaded"

# 1. Our own sentences (vlm.py and main.py write exactly these in English).
SENTENCES = {
    "It looks open.": {"fr": "Ça a l'air ouvert.", "ar": "شكلو مفتوح."},
    "It looks closed.": {"fr": "Ça a l'air fermé.", "ar": "شكلو مسكّر."},
    "Yes, I think so.": {"fr": "Oui, je crois.", "ar": "إي، بظن."},
    "No, I don't think so.": {"fr": "Non, je ne crois pas.", "ar": "لا، ما بظن."},
    "I'm not sure.": {"fr": "Je n'en suis pas sûr.", "ar": "مش متأكّد."},
    "Let me look closer…": {"fr": "Je regarde de plus près…", "ar": "خلّيني اطّلع منيح…"},
}

# 2. One word.
WORDS = {
    "yellow": {"fr": "jaune", "ar": "أصفر"}, "red": {"fr": "rouge", "ar": "أحمر"},
    "green": {"fr": "vert", "ar": "أخضر"}, "blue": {"fr": "bleu", "ar": "أزرق"},
    "black": {"fr": "noir", "ar": "أسود"}, "white": {"fr": "blanc", "ar": "أبيض"},
    "gray": {"fr": "gris", "ar": "رمادي"}, "grey": {"fr": "gris", "ar": "رمادي"},
    "brown": {"fr": "marron", "ar": "بنّي"}, "orange": {"fr": "orange", "ar": "برتقالي"},
    "pink": {"fr": "rose", "ar": "زهري"}, "purple": {"fr": "violet", "ar": "بنفسجي"},
    "beige": {"fr": "beige", "ar": "بيج"}, "silver": {"fr": "argenté", "ar": "فضّي"},
    "gold": {"fr": "doré", "ar": "ذهبي"},
    "yes": {"fr": "oui", "ar": "إي"}, "no": {"fr": "non", "ar": "لا"},
    "open": {"fr": "ouvert", "ar": "مفتوح"}, "closed": {"fr": "fermé", "ar": "مسكّر"},
    "bag": {"fr": "un sac", "ar": "شنطة"}, "phone": {"fr": "un téléphone", "ar": "تلفون"},
    "bottle": {"fr": "une bouteille", "ar": "قنينة"}, "cup": {"fr": "une tasse", "ar": "فنجان"},
    "book": {"fr": "un livre", "ar": "كتاب"}, "laptop": {"fr": "un ordinateur portable", "ar": "لابتوب"},
    "window": {"fr": "une fenêtre", "ar": "شبّاك"}, "wall": {"fr": "un mur", "ar": "حيط"},
    "bed": {"fr": "un lit", "ar": "تخت"}, "pillow": {"fr": "un coussin", "ar": "مخدّة"},
    "cushion": {"fr": "un coussin", "ar": "مخدّة"}, "keys": {"fr": "des clés", "ar": "مفاتيح"},
}


def _add_object_names():
    """The 18 objects of our YOLO model, already translated in detector.py."""
    try:
        import detector
        for key, (one, _) in detector.NAMES["en"].items():
            WORDS.setdefault(one, {"fr": detector.NAMES["fr"][key][0], "ar": detector.NAMES["ar"][key][0]})
    except Exception:
        pass


def load_models():
    """In the background, like the other models. Without sentencepiece: steps 1, 2 and 4 only."""
    global _state
    _add_object_names()
    try:
        from transformers import AutoModelForSeq2SeqLM, AutoTokenizer
        _state = "loading"
        for lang, name in MODELS.items():
            tokenizer = AutoTokenizer.from_pretrained(name)
            model = AutoModelForSeq2SeqLM.from_pretrained(name)
            model.eval()
            _models[lang] = (tokenizer, model)
        _state = "ready"
        print("Translator: ready (English -> French, Arabic)")
    except Exception as e:
        _state = f"not available: {e}"
        print(f"Translator: not available ({e}). Short answers use the built-in words.")


def status() -> dict:
    return {"state": _state, "languages": sorted(_models)}


def _machine(text: str, lang: str):
    pair = _models.get(lang)
    if pair is None:
        return None
    tokenizer, model = pair
    try:
        import torch
        with _lock, torch.inference_mode():
            inputs = tokenizer([PREFIX.get(lang, "") + text], return_tensors="pt", truncation=True)
            out = model.generate(**inputs, max_new_tokens=80, num_beams=2)
        return tokenizer.batch_decode(out, skip_special_tokens=True)[0].strip() or None
    except Exception as e:
        print(f"Translator: failed ({e})")
        return None


def to_language(text: str, lang: str) -> str:
    """An English answer of the VLM -> the user's language."""
    if not text or lang == "en":
        return text
    if text in SENTENCES:
        return SENTENCES[text].get(lang, text)
    bare = re.sub(r"[.!?…]+$", "", text.strip()).lower()
    if bare.startswith(("a ", "an ", "the ")):
        bare = bare.split(" ", 1)[1]
    if bare in WORDS and lang in WORDS[bare]:
        word = WORDS[bare][lang]
        return word[0].upper() + word[1:] + "."
    translated = _machine(text, lang)
    return translated or text


if __name__ == "__main__":
    load_models()
    for sentence in ["Yellow.", "It looks open.", "A black bag on the yellow couch.", "I'm not sure."]:
        for lang in ("fr", "ar"):
            print(f"{sentence!r:40} {lang} -> {to_language(sentence, lang)}")
