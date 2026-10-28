"""Step 4.3: real object detection with YOLO, used by /describe.

Test alone:  python detector.py "C:\\path\\to\\photo.jpg" en
"""
import sys
import time
from collections import Counter

from ultralytics import YOLO

# Pretrained model for now (Open Images, 601 classes).
# In 4.5b we replace it with our own trained model (18 classes).
MODEL_PATH = "yolov8n-oiv7.pt"
CONF = 0.30          # ignore detections YOLO is less than 30% sure about

model = YOLO(MODEL_PATH)   # loaded once, when the server starts

# Open Images name -> our class name. Everything else is ignored.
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

# Things that block the way when they are in front and close (big in the photo)
OBSTACLES = {"person", "chair", "table", "car", "bus", "truck", "motorcycle",
             "bicycle", "pole", "tree", "bench", "bin", "cone", "couch"}

# (singular, plural) in each language
NAMES = {
    "en": {"person": ("person", "people"), "chair": ("chair", "chairs"), "table": ("table", "tables"),
           "door": ("door", "doors"), "stairs": ("stairs", "stairs"), "car": ("car", "cars"),
           "bus": ("bus", "buses"), "truck": ("truck", "trucks"), "motorcycle": ("motorcycle", "motorcycles"),
           "bicycle": ("bicycle", "bicycles"), "pole": ("pole", "poles"), "tree": ("tree", "trees"),
           "bench": ("bench", "benches"), "bin": ("bin", "bins"),
           "traffic light": ("traffic light", "traffic lights"), "cone": ("cone", "cones"),
           "couch": ("couch", "couches"), "sign": ("sign", "signs")},
    "ar": {"person": ("شخص", "أشخاص"), "chair": ("كرسي", "كراسي"), "table": ("طاولة", "طاولات"),
           "door": ("باب", "أبواب"), "stairs": ("درج", "أدراج"), "car": ("سيارة", "سيارات"),
           "bus": ("باص", "باصات"), "truck": ("شاحنة", "شاحنات"), "motorcycle": ("دراجة نارية", "دراجات نارية"),
           "bicycle": ("دراجة هوائية", "دراجات هوائية"), "pole": ("عمود", "أعمدة"), "tree": ("شجرة", "أشجار"),
           "bench": ("مقعد", "مقاعد"), "bin": ("حاوية نفايات", "حاويات نفايات"),
           "traffic light": ("إشارة سير", "إشارات سير"), "cone": ("مخروط", "مخاريط"),
           "couch": ("كنبة", "كنبات"), "sign": ("لافتة", "لافتات")},
    "fr": {"person": ("personne", "personnes"), "chair": ("chaise", "chaises"), "table": ("table", "tables"),
           "door": ("porte", "portes"), "stairs": ("escalier", "escaliers"), "car": ("voiture", "voitures"),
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
STOP = {"en": "Stop! Stairs in front of you.", "ar": "قف! يوجد درج أمامك.", "fr": "Stop ! Escalier devant vous."}
CAREFUL = {"en": "Careful: {} very close in front of you.",
           "ar": "انتبه: {} قريب جداً أمامك.",
           "fr": "Attention : {} très proche devant vous."}


def position_of(left, right):
    """Left, center or right, from the middle of the box (0 = left edge, 1 = right edge)."""
    cx = (left + right) / 2
    if cx < 0.33:
        return "left"
    if cx > 0.66:
        return "right"
    return "center"


def detect(image):
    """Run YOLO on one photo (file path, PIL image or numpy array). Returns our objects only."""
    result = model(image, imgsz=640, conf=CONF, verbose=False)[0]
    objects = []
    for box in result.boxes:
        name = MAPPING.get(result.names[int(box.cls)])
        if name is None:
            continue                      # House, Plant... not useful for a blind user
        left, top, right, bottom = [round(float(v), 3) for v in box.xyxyn[0]]
        pos = position_of(left, right)
        big = (bottom - top) > 0.4        # takes more than 40% of the photo height = close
        hazard = name == "stairs" or (name in OBSTACLES and pos == "center" and big)
        objects.append({
            "name": name,
            "position": pos,
            "distance_m": None,           # filled in step 4.4 (depth)
            "box": [left, top, right, bottom],
            "hazard": hazard,
        })
    return objects


def build_text(objects, lang="en"):
    """'In front of you: 1 table and 5 chairs. On your left: 1 door.'"""
    lang = lang if lang in NAMES else "en"
    if not objects:
        return NOTHING[lang]
    parts = []
    for pos in ("center", "left", "right"):
        counts = Counter(o["name"] for o in objects if o["position"] == pos)
        if not counts:
            continue
        items = [f"{n} {NAMES[lang][name][0 if n == 1 else 1]}" for name, n in counts.most_common()]
        listed = items[0] if len(items) == 1 else ", ".join(items[:-1]) + AND[lang] + items[-1]
        parts.append(f"{WHERE[lang][pos]}: {listed}.")
    return " ".join(parts)


def build_alert(objects, lang="en"):
    """Stop for stairs, Careful for a close obstacle in front, else None."""
    lang = lang if lang in NAMES else "en"
    if any(o["name"] == "stairs" for o in objects):
        return {"level": "stop", "text": STOP[lang]}
    close = [o for o in objects if o["hazard"]]
    if close:
        return {"level": "careful", "text": CAREFUL[lang].format(NAMES[lang][close[0]["name"]][0])}
    return None


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")
    photo = sys.argv[1]
    lang = sys.argv[2] if len(sys.argv) > 2 else "en"
    model(photo, verbose=False)           # warm-up: the first run is always slow
    start = time.time()
    objs = detect(photo)
    ms = round((time.time() - start) * 1000)
    for o in objs:
        print(o)
    print("Text :", build_text(objs, lang))
    print("Alert:", build_alert(objs, lang))
    print("Time :", ms, "ms")