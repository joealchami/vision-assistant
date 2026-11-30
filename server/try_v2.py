"""nav_v1 against nav_v2 on the same door photos (step 4.5c).

    python try_v2.py

nav_v2 was fine-tuned from nav_v1 with 6,484 extra door photos and two new
classes, door-open and door-half-open. This shows, photo by photo, what each
model says. Nothing in the server is changed; this file only reads.
"""

import pathlib

from PIL import Image
from ultralytics import YOLO

FOLDER = pathlib.Path.home() / "Desktop" / "door_v2"
HERE = pathlib.Path(__file__).parent

KIND = {"1": "closed", "2": "closed", "3": "closed", "4": "closed",
        "5": "doorway", "6": "doorway", "7": "doorway", "8": "doorway",
        "9": "open", "10": "open", "11": "open"}

CONF = 0.25
SIZE = 960


def doors(result):
    """Only the door-ish boxes, as 'door-open 0.71'."""
    out = []
    for box in result.boxes:
        name = result.names[int(box.cls)]
        if "door" in name:
            out.append(f"{name} {float(box.conf):.2f}")
    return ", ".join(out) or "-"


photos = sorted((p for p in FOLDER.iterdir()
                 if p.suffix.lower() in (".jpg", ".jpeg", ".png") and p.is_file()),
                key=lambda p: int("".join(c for c in p.stem if c.isdigit()) or 0))
if not photos:
    print(f"No photos in {FOLDER}")
    raise SystemExit(1)

one = YOLO(str(HERE / "nav_v1.pt"))
two = YOLO(str(HERE / "nav_v2.pt"))

score = {}
for file in photos:
    kind = KIND.get(file.stem, "?")
    photo = Image.open(file).convert("RGB")
    a = one(photo, imgsz=SIZE, conf=CONF, verbose=False)[0]
    b = two(photo, imgsz=SIZE, conf=CONF, verbose=False)[0]

    found_v2 = doors(b) != "-"
    score.setdefault(kind, [0, 0])
    score[kind][1] += 1
    score[kind][0] += 1 if found_v2 else 0

    print(f"\n{file.name}  ({kind})")
    print(f"    nav_v1 : {doors(a)}")
    print(f"    nav_v2 : {doors(b)}")

print("\n" + "=" * 60)
for kind in ("closed", "doorway", "open"):
    if kind in score:
        got, total = score[kind]
        print(f"{kind:10s} nav_v2 found a door in {got} of {total}")
print("\nnav_v1 found 4 of 4 closed, 0 of 4 doorway, 0 of 3 open.")
