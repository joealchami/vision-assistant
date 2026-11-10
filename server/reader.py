"""Step 4.6 A: read the text on signs (OCR): English/French and Arabic, also mixed on one sign.

Test alone:  python reader.py "C:\\path\\to\\photo.jpg"
"""
import difflib
import re
import sys
import time

import numpy as np
from PIL import Image
import easyocr
from easyocr.utils import reformat_input

# Two readers: one model for both mixed Latin letters up with Arabic digits ("E" read as "٤").
reader_en = easyocr.Reader(["en"], gpu=False, verbose=False)        # English + French (no accents)
reader_ar = easyocr.Reader(["ar", "en"], gpu=False, verbose=False)  # Arabic

MIN_CONF = 0.30     # ignore text EasyOCR is less than 30% sure about
GROW = 0.40         # YOLO's box often holds only part of the sign: grow it 40% on each side
MIN_SIDE = 600      # small crops are enlarged: small letters read better
MAX_SIDE = 800      # big crops are shrunk: faster

ARABIC_LETTERS = re.compile(r"[\u0621-\u064A]")    # Arabic letters (not the Arabic digits ٠-٩)
ARABIC_DIGITS = re.compile(r"[\u0660-\u0669]")
LATIN = re.compile(r"[A-Za-z]")

# Words often written on signs. A word read almost like one of them is corrected to it
# ("DRIVEWHY" -> "DRIVEWAY"). Add more when tests show new ones.
SIGN_WORDS = """
STOP PRIVATE DRIVEWAY ENTER ENTRANCE EXIT KEEP OUT DANGER CAUTION WARNING NOTICE
PUSH PULL OPEN CLOSED PARKING ONLY STAFF AUTHORIZED TOILET TOILETS MEN WOMEN
ELEVATOR LIFT STAIRS EMERGENCY FIRE PHARMACY HOSPITAL SCHOOL STREET ROAD SLOW
YIELD STATION POLICE BANK HOTEL RESTAURANT CAFE MARKET SHOP OFFICE ROOM FLOOR
SORTIE ENTREE INTERDIT STATIONNEMENT PRIVE POUSSER TIRER OUVERT FERME ATTENTION
ARRET TOILETTES ASCENSEUR ESCALIER PHARMACIE HOPITAL ECOLE SENS UNIQUE RUE
""".split()


def crop(image: Image.Image, box) -> Image.Image:
    """Cut the sign out of the photo, grown so the whole sign is inside, at a good size to read."""
    w, h = image.size
    left, top, right, bottom = box
    bw, bh = right - left, bottom - top
    part = image.crop((max(0, int((left - GROW * bw) * w)), max(0, int((top - GROW * bh) * h)),
                       min(w, int((right + GROW * bw) * w)), min(h, int((bottom + GROW * bh) * h))))
    side = max(part.size)
    if side < MIN_SIDE:
        scale = MIN_SIDE / side
        part = part.resize((int(part.width * scale), int(part.height * scale)), Image.LANCZOS)
    elif side > MAX_SIDE:
        part.thumbnail((MAX_SIDE, MAX_SIDE))
    return part


def clean(word: str) -> str:
    """Fix common OCR mistakes in Latin words: 'ST0P' -> 'STOP', 'DRIVEWHY' -> 'DRIVEWAY'."""
    if not LATIN.search(word):
        return word                                    # Arabic or a number: keep it
    word = word.replace("0", "O").replace("1", "I")
    if len(word) >= 4:
        close = difflib.get_close_matches(word.upper(), SIGN_WORDS, n=1, cutoff=0.8)
        if close:
            fixed = close[0]
            return fixed if word.isupper() else fixed.capitalize()
    return word


def is_arabic(text: str) -> bool:
    """Real Arabic words: Arabic letters, no Latin letters, no Arabic digits (those are misread Latin)."""
    return (len(ARABIC_LETTERS.findall(text)) >= 2
            and not LATIN.search(text) and not ARABIC_DIGITS.search(text))


def to_piece(corners, text, conf):
    """EasyOCR result -> (top, bottom, left, right, text, confidence)."""
    xs = [p[0] for p in corners]
    ys = [p[1] for p in corners]
    return (min(ys), max(ys), min(xs), max(xs), text, conf)


def in_reading_order(found):
    """Group pieces into lines (top to bottom). In each line: Arabic right to left, Latin left to right."""
    found = sorted(found, key=lambda p: (p[0] + p[1]) / 2)
    lines = []
    for p in found:
        middle = (p[0] + p[1]) / 2
        if lines and abs(middle - lines[-1]["middle"]) < (p[1] - p[0]) * 0.6:
            lines[-1]["pieces"].append(p)              # same height as the previous piece: same line
        else:
            lines.append({"middle": middle, "pieces": [p]})
    words = []
    for line in lines:
        arabic = any(ARABIC_LETTERS.search(p[4]) for p in line["pieces"])
        ordered = sorted(line["pieces"], key=lambda p: p[2], reverse=arabic)
        words += [clean(w) for p in ordered for w in p[4].split()]
    return " ".join(words)


def read_text(image: Image.Image, box=None) -> str:
    """Find WHERE the text is once, then read it: English/French first,
    and only the pieces English could not read with the Arabic reader."""
    part = crop(image, box) if box else image
    img, grey = reformat_input(np.array(part))

    # 1) Detection (the slow part), done only once: where are the lines of text?
    horizontal, free = reader_en.detect(img, canvas_size=MAX_SIDE)
    horizontal, free = horizontal[0], free[0]
    if not horizontal and not free:
        return ""

    # 2) Recognition in English/French
    english = [to_piece(*r) for r in reader_en.recognize(grey, horizontal, free)]
    good = [p for p in english if p[5] >= MIN_CONF and LATIN.search(p[4])]

    # 3) Recognition in Arabic, only for the pieces English could not read
    unread = [p for p in english if p not in good]
    if unread:
        boxes = [[int(p[2]), int(p[3]), int(p[0]), int(p[1])] for p in unread]   # x_min, x_max, y_min, y_max
        arabic = [to_piece(*r) for r in reader_ar.recognize(grey, boxes, [])]
        good += [a for a in arabic if a[5] >= MIN_CONF and is_arabic(a[4])]

    return in_reading_order(good)


def read_signs(image: Image.Image, objects: list) -> list:
    """Add a 'text' field to every sign YOLO found."""
    for o in objects:
        if o["name"] == "sign":
            o["text"] = read_text(image, o["box"]) or None
    return objects


if __name__ == "__main__":
    import detector

    sys.stdout.reconfigure(encoding="utf-8")
    photo = Image.open(sys.argv[1]).convert("RGB")
    objects = detector.detect(photo)
    signs = [o for o in objects if o["name"] == "sign"]

    blank = np.zeros((64, 64, 3), dtype=np.uint8)
    reader_en.readtext(blank)                         # warm-up: the first read is always slow
    reader_ar.readtext(blank)

    start = time.time()
    read_signs(photo, objects)
    ms = round((time.time() - start) * 1000)
    if not signs:
        print("No sign found by YOLO. Whole photo:", read_text(photo))
    for o in signs:
        print(f"Sign ({o['position']}): {o['text']}")
        with open("last_sign.txt", "w", encoding="utf-8") as f:   # open it to see the Arabic in the right order
            f.write(o["text"] or "")
    print("OCR time:", ms, "ms")