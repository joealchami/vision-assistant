"""Does nav_v1 see a door when the door is OPEN? (step 7.5 / 4.5c)

    python try_doors.py

Reads Desktop/door_v2: the same doorway photographed three ways.
nav_v1 has ONE class "door", trained almost only on closed doors, so the guess is:
closed is found, open and doorway are not. This prints the numbers that show it.

Nothing in the server is changed. This file only reads.
"""

import pathlib

from PIL import Image

import detector

FOLDER = pathlib.Path.home() / "Desktop" / "door_v2"

# What a person sees in each photo (written by hand after looking at them).
KIND = {"1": "closed", "2": "closed", "3": "closed", "4": "closed",
        "5": "doorway", "6": "doorway", "7": "doorway", "8": "doorway",
        "9": "open", "10": "open", "11": "open"}

CONF = 0.15        # under our 0.30, to also see what is just below the bar

photos = sorted((p for p in FOLDER.iterdir()
                 if p.suffix.lower() in (".jpg", ".jpeg", ".png") and p.is_file()),
                key=lambda p: int("".join(c for c in p.stem if c.isdigit()) or 0))
if not photos:
    print(f"No photos in {FOLDER}")
    raise SystemExit(1)

score = {}

print(f"{'photo':12s} {'should be':10s}  what nav_v1 found (conf >= 0.15)")
print("-" * 70)
for file in photos:
    kind = KIND.get(file.stem, "?")
    result = detector.model(Image.open(file).convert("RGB"),
                            imgsz=detector.IMGSZ, conf=CONF, verbose=False)[0]

    found = []
    best_door = 0.0
    for box in result.boxes:
        name = result.names[int(box.cls)]
        name = name if name in detector.NAMES["en"] else detector.MAPPING.get(name, name)
        conf = float(box.conf)
        found.append(f"{name} {conf:.2f}")
        if name == "door":
            best_door = max(best_door, conf)

    # Our server keeps a door only at 0.30 and up (detector.MIN_CONF).
    passes = best_door >= detector.MIN_CONF.get("door", 0.30)
    mark = "OK " if passes else "   "
    score.setdefault(kind, [0, 0])
    score[kind][1] += 1
    score[kind][0] += 1 if passes else 0

    print(f"{file.name:12s} {kind:10s}  {mark}" + (", ".join(found) or "-"))

print("\n" + "=" * 70)
for kind in ("closed", "doorway", "open"):
    if kind in score:
        got, total = score[kind]
        print(f"{kind:10s} the server would see a door in {got} of {total}")
print("\nIf 'closed' is high and 'open'/'doorway' is 0, nav_v2 really is needed:")
print("three classes (door_closed, door_open, door_half) instead of one.")
