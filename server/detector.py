"""Steps 4.3–4.7: object detection with YOLO, sentences and alerts for /describe.

Test alone:  python detector.py "C:\\path\\to\\photo.jpg" en
"""
import os
import sys
import time
from collections import Counter

from ultralytics import YOLO

# Our own model, trained on our 18 classes (step 4.5b).
# To compare with the old pretrained one, put back: "yolov8n-oiv7.pt"
# Step 4.5c: nav_v2 was fine-tuned from nav_v1 with 6,484 more door photos (Roboflow
# "door and stairs", CC BY 4.0) and two new classes, door-open and door-half-open, so the
# assistant can answer "is the door open or closed?". On our 12 university photos it finds
# 63% of the objects against 59% for nav_v1. The old model is still here:
#   PowerShell:  $env:YOLO_MODEL="nav_v1.pt"
MODEL_PATH = os.getenv("YOLO_MODEL", "nav_v2.pt")
# Step 7.5: the photo is shrunk to this before YOLO. Smaller is faster, but a far object
# becomes a few pixels and is missed. Measured on 12 real photos from the university:
#   416 px: 41% found, 55 ms     640 px: 35%, 80 ms     960 px: 47%, 140 ms
# Doors went from 50% to 67% at 960, so 960 it is. If a slower laptop struggles, lower it
# without touching the code:   PowerShell:  $env:YOLO_SIZE="416"
IMGSZ = int(os.getenv("YOLO_SIZE", "960"))
BASE_CONF = 0.20     # YOLO gives us everything above 20%, then each class has its own minimum

# Step 4.7 fixes: how sure YOLO must be, per class (default 30%).
MIN_CONF = {
    "person": 0.25,  # missed people: accept a bit less sure (missing a person is worse)
    "door": 0.30,    # windows were taken for doors
    # Step 4.5c: nav_v2 also knows an open and a half-open door.
    "door-open": 0.30,
    "door-half-open": 0.30,
    "bin": 0.50,     # false bins
}
DEFAULT_CONF = 0.30
STAIRS_MIN_BOTTOM = 0.70  # see keep() below
DOOR_MIN_BOTTOM = 0.45   # a door reaches the lower part of the photo; a window usually doesn't.
                         # Step 4.2: 0.55 / 0.60 found only 2 of 10 real doors on our own photos
                         # and rejected nothing, so both were relaxed. 0.30 / 0.45 finds 5 of 10
                         # with no window mistaken for a door.

model = YOLO(MODEL_PATH)   # loaded once, when the server starts

# Only for the old model: Open Images name -> our class name.
# Our own model already gives our names directly.
MAPPING = {
    "Person": "person", "Man": "person", "Woman": "person", "Boy": "person", "Girl": "person",
    "Chair": "chair",
    "Table": "table", "Desk": "table", "Kitchen & dining room table": "table",
    "Door": "door", "Stairs": "stairs",
    "Car": "car", "Van": "car", "Bus": "bus", "Truck": "truck",
    "Motorcycle": "motorcycle", "Bicycle": "bicycle",
    "Street light": "pole", "Tree": "tree", "Bench": "bench",
    "Waste container": "bin", "Traffic light": "traffic light",
    "Couch": "couch", "Traffic sign": "sign", "Stop sign": "sign",
}

# Things that block the way when they are in front and close
OBSTACLES = {"person", "chair", "table", "car", "bus", "truck", "motorcycle",
             "bicycle", "pole", "tree", "bench", "bin", "cone", "couch"}

# Name when there is ONE: "a chair", "stairs", "une chaise", "باب" (no "1 stairs")
ONE = {
    "en": {"person": "a person", "chair": "a chair", "table": "a table", "door": "a door", "door-open": "an open door",
           "door-half-open": "a half-open door",
           "stairs": "stairs", "car": "a car", "bus": "a bus", "truck": "a truck",
           "motorcycle": "a motorcycle", "bicycle": "a bicycle", "pole": "a pole", "tree": "a tree",
           "bench": "a bench", "bin": "a bin", "traffic light": "a traffic light", "cone": "a cone",
           "couch": "a couch", "sign": "a sign"},
    "ar": {"person": "شخص", "chair": "كرسي", "table": "طاولة", "door": "باب", "door-open": "باب مفتوح",
           "door-half-open": "باب نصف مفتوح", "stairs": "درج",
           "car": "سيارة", "bus": "باص", "truck": "شاحنة", "motorcycle": "دراجة نارية",
           "bicycle": "دراجة هوائية", "pole": "عمود", "tree": "شجرة", "bench": "مقعد",
           "bin": "حاوية نفايات", "traffic light": "إشارة سير", "cone": "مخروط", "couch": "كنبة",
           "sign": "لافتة"},
    "fr": {"person": "une personne", "chair": "une chaise", "table": "une table", "door": "une porte", "door-open": "une porte ouverte",
           "door-half-open": "une porte entrouverte",
           "stairs": "un escalier", "car": "une voiture", "bus": "un bus", "truck": "un camion",
           "motorcycle": "une moto", "bicycle": "un vélo", "pole": "un poteau", "tree": "un arbre",
           "bench": "un banc", "bin": "une poubelle", "traffic light": "un feu de circulation",
           "cone": "un cône", "couch": "un canapé", "sign": "un panneau"},
}

# (singular, plural): the plural is used with a number, "3 chairs"
NAMES = {
    "en": {"person": ("person", "people"), "chair": ("chair", "chairs"), "table": ("table", "tables"),
           "door": ("door", "doors"),
           "door-open": ("open door", "open doors"),
           "door-half-open": ("half-open door", "half-open doors"), "stairs": ("stairs", "stairs"), "car": ("car", "cars"),
           "bus": ("bus", "buses"), "truck": ("truck", "trucks"), "motorcycle": ("motorcycle", "motorcycles"),
           "bicycle": ("bicycle", "bicycles"), "pole": ("pole", "poles"), "tree": ("tree", "trees"),
           "bench": ("bench", "benches"), "bin": ("bin", "bins"),
           "traffic light": ("traffic light", "traffic lights"), "cone": ("cone", "cones"),
           "couch": ("couch", "couches"), "sign": ("sign", "signs")},
    "ar": {"person": ("شخص", "أشخاص"), "chair": ("كرسي", "كراسي"), "table": ("طاولة", "طاولات"),
           "door": ("باب", "أبواب"),
           "door-open": ("باب مفتوح", "أبواب مفتوحة"),
           "door-half-open": ("باب نصف مفتوح", "أبواب نصف مفتوحة"), "stairs": ("درج", "أدراج"), "car": ("سيارة", "سيارات"),
           "bus": ("باص", "باصات"), "truck": ("شاحنة", "شاحنات"), "motorcycle": ("دراجة نارية", "دراجات نارية"),
           "bicycle": ("دراجة هوائية", "دراجات هوائية"), "pole": ("عمود", "أعمدة"), "tree": ("شجرة", "أشجار"),
           "bench": ("مقعد", "مقاعد"), "bin": ("حاوية نفايات", "حاويات نفايات"),
           "traffic light": ("إشارة سير", "إشارات سير"), "cone": ("مخروط", "مخاريط"),
           "couch": ("كنبة", "كنبات"), "sign": ("لافتة", "لافتات")},
    "fr": {"person": ("personne", "personnes"), "chair": ("chaise", "chaises"), "table": ("table", "tables"),
           "door": ("porte", "portes"),
           "door-open": ("porte ouverte", "portes ouvertes"),
           "door-half-open": ("porte entrouverte", "portes entrouvertes"), "stairs": ("escalier", "escaliers"), "car": ("voiture", "voitures"),
           "bus": ("bus", "bus"), "truck": ("camion", "camions"), "motorcycle": ("moto", "motos"),
           "bicycle": ("vélo", "vélos"), "pole": ("poteau", "poteaux"), "tree": ("arbre", "arbres"),
           "bench": ("banc", "bancs"), "bin": ("poubelle", "poubelles"),
           "traffic light": ("feu de circulation", "feux de circulation"), "cone": ("cône", "cônes"),
           "couch": ("canapé", "canapés"), "sign": ("panneau", "panneaux")},
}

WHERE = {
    "en": {"center": "In front of you", "left": "On your left", "right": "On your right"},
    "ar": {"center": "أمامك", "left": "على يسارك", "right": "على يمينك"},
    "fr": {"center": "Devant vous", "left": "À votre gauche", "right": "À votre droite"},
}
NOTHING = {"en": "Nothing detected.", "ar": "لا يوجد شيء أمامك.", "fr": "Rien détecté."}
AND = {"en": " and ", "ar": " و", "fr": " et "}
SEP = {"en": ", ", "ar": "، ", "fr": ", "}
DIST = {"en": "about {} meters", "ar": "على بعد {} متر تقريبًا", "fr": "à environ {} mètres"}
# Step 7.5: "about 1 meters" was wrong, and "0.5 meters" is clearer said in centimetres.
DIST_CM = {"en": "about {} centimeters", "ar": "على بعد {} سم تقريبًا", "fr": "à environ {} centimètres"}
DIST_ONE = {"en": "about 1 meter", "ar": "على بعد متر تقريبًا", "fr": "à environ 1 mètre"}
DIST_TWO_AR = "على بعد مترين تقريبًا"      # Arabic has its own word for two

STOP = {"en": "Stop! Stairs in front of you.",
        "ar": "قف! يوجد درج أمامك.",
        "fr": "Stop ! Escalier devant vous."}
STOP_AT = {"en": "Stop! Stairs in front of you, {}.",
           "ar": "قف! يوجد درج أمامك، {}.",
           "fr": "Stop ! Escalier devant vous, {}."}
CAREFUL = {"en": "Careful: {} very close in front of you.",
           "ar": "انتبه: {} قريب جداً أمامك.",
           "fr": "Attention : {} très proche devant vous."}
WALL_TEXT = {"en": "Careful: something very close in front of you.",
             "ar": "انتبه: يوجد شيء قريب جداً أمامك.",
             "fr": "Attention : quelque chose de très proche devant vous."}

NEAR = 1.5        # meters: obstacle in front closer than this = Careful
STAIRS_STOP = 3   # meters: stairs closer than this = Stop
WALL = 0.7        # meters: anything straight ahead closer than this = Careful


def distance_text(metres, lang="en"):
    """0.5 -> "about 50 centimeters", 1 -> "about 1 meter", 3 -> "about 3 meters"."""
    if metres is None:
        return ""
    if metres < 1:
        return DIST_CM[lang].format(int(round(metres * 100 / 10) * 10))
    if metres == 1:
        return DIST_ONE[lang]
    if lang == "ar" and metres == 2:
        return DIST_TWO_AR
    return DIST[lang].format(meters(metres))


def overlap(one, other):
    """How close two boxes are to being the SAME box, 0 to 1 (intersection over union).

    An earlier version compared the shared part to the smaller box. That removed real
    objects: in the lab a far table sits entirely inside the box of a near table, so the
    far one was thrown away. This measure only reaches 1 when both boxes are in the same
    place AND the same size, which is what "the same thing named twice" looks like."""
    ax1, ay1, ax2, ay2 = one
    bx1, by1, bx2, by2 = other
    wide = max(0.0, min(ax2, bx2) - max(ax1, bx1))
    high = max(0.0, min(ay2, by2) - max(ay1, by1))
    both = wide * high
    whole = ((ax2 - ax1) * (ay2 - ay1)) + ((bx2 - bx1) * (by2 - by1)) - both
    return both / whole if whole > 0 else 0.0


def drop_overlaps(objects, most=0.6):
    """Step 7.5: the same chest of drawers was reported as a couch AND a chair, and one couch
    as two couches. When two boxes cover each other, keep only the one YOLO is surer about."""
    kept = []
    for o in sorted(objects, key=lambda o: o.get("confidence", 0), reverse=True):
        if all(overlap(o["box"], k["box"]) <= most for k in kept):
            kept.append(o)
    return kept


def position_of(left, right):
    """Left, center or right. A wide object that covers the middle of the photo is in front of you."""
    if left < 0.5 < right:
        return "center"
    cx = (left + right) / 2
    if cx < 0.33:
        return "left"
    if cx > 0.66:
        return "right"
    return "center"


def keep(name, conf, box):
    """Step 4.7 fixes: each class has its own minimum, and a door must reach the lower part."""
    if conf < MIN_CONF.get(name, DEFAULT_CONF):
        return False
    # Step 4.5c: the blinds on a door read as stairs (0.60 sure). Real stairs are under your
    # feet, so their box reaches the lower part of the photo; that false one stopped at 0.59.
    if name == "stairs" and box[3] < STAIRS_MIN_BOTTOM:
        return False
    if name.startswith("door") and box[3] < DOOR_MIN_BOTTOM:
        return False                      # high up in the photo: probably a window
    return True


def detect(image):
    """Run YOLO on one photo (file path, PIL image or numpy array). Returns our objects only."""
    result = model(image, imgsz=IMGSZ, conf=BASE_CONF, verbose=False)[0]
    objects = []
    for box in result.boxes:
        raw = result.names[int(box.cls)]
        name = raw if raw in NAMES["en"] else MAPPING.get(raw)   # our model: our names; old model: mapping
        if name is None:
            continue                      # House, Plant... not useful for a blind user
        left, top, right, bottom = [round(float(v), 3) for v in box.xyxyn[0]]
        if not keep(name, float(box.conf), (left, top, right, bottom)):
            continue
        pos = position_of(left, right)
        big = (bottom - top) > 0.4        # first guess, before we know the meters
        hazard = name == "stairs" or (name in OBSTACLES and pos == "center" and big)
        objects.append({
            "name": name,
            "position": pos,
            "distance_m": None,           # filled by depth.add_distances
            "box": [left, top, right, bottom],
            "hazard": hazard,
            "confidence": round(float(box.conf), 2),
        })
    return drop_overlaps(objects)


def meters(d):
    """1.0 -> '1', 1.5 -> '1.5'"""
    return f"{d:g}"


def update_hazards(objects):
    """Once distances are known, use real meters instead of the box size."""
    for o in objects:
        if o["distance_m"] is not None and o["name"] in OBSTACLES:
            o["hazard"] = o["position"] == "center" and o["distance_m"] <= NEAR
    return objects


def say_count(lang, name, n):
    """1 -> 'a chair' / 'stairs' / 'باب'; 3 -> '3 chairs'."""
    if n == 1:
        return ONE[lang][name]
    return f"{n} {NAMES[lang][name][1]}"


def build_text(objects, lang="en"):
    """'In front of you: a table and 5 chairs, about 1.5 meters. On your left: a door, about 3 meters.'"""
    lang = lang if lang in NAMES else "en"
    if not objects:
        return NOTHING[lang]
    parts = []
    for pos in ("center", "left", "right"):
        group = [o for o in objects if o["position"] == pos]
        if not group:
            continue
        counts = Counter(o["name"] for o in group)
        items = [say_count(lang, name, n) for name, n in counts.most_common()]
        listed = items[0] if len(items) == 1 else ", ".join(items[:-1]) + AND[lang] + items[-1]
        dists = [o["distance_m"] for o in group if o["distance_m"] is not None]
        if dists:                                   # the closest one in this direction
            listed += SEP[lang] + distance_text(min(dists), lang)
        parts.append(f"{WHERE[lang][pos]}: {listed}.")
    return " ".join(parts)


def build_alert(objects, lang="en", closest_front=None):
    """Stop for close stairs, Careful for a close obstacle or a wall, else None."""
    lang = lang if lang in NAMES else "en"

    stairs = [o["distance_m"] for o in objects if o["name"] == "stairs"]
    if stairs:
        known = [d for d in stairs if d is not None]
        d = min(known) if known else None
        if d is None:
            return {"level": "stop", "text": STOP[lang]}
        if d <= STAIRS_STOP:
            return {"level": "stop", "text": STOP_AT[lang].format(distance_text(d, lang))}

    close = [o for o in objects if o["hazard"] and o["name"] != "stairs"]
    if close:
        nearest = min(close, key=lambda o: o["distance_m"] if o["distance_m"] is not None else 99)
        return {"level": "careful", "text": CAREFUL[lang].format(NAMES[lang][nearest["name"]][0])}

    if closest_front is not None and closest_front < WALL:
        return {"level": "careful", "text": WALL_TEXT[lang]}
    return None


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")
    photo = sys.argv[1]
    lang = sys.argv[2] if len(sys.argv) > 2 else "en"
    model(photo, imgsz=IMGSZ, verbose=False)   # warm-up: the first run is always slow
    start = time.time()
    objs = detect(photo)
    ms = round((time.time() - start) * 1000)
    print("Model:", MODEL_PATH)
    for o in objs:
        print(o)
    print("Text :", build_text(objs, lang))
    print("Alert:", build_alert(objs, lang))
    print("Time :", ms, "ms")