"""Step 4.5c: what does the assistant answer to "is the door open or closed?"

    python try_door_ask.py

Runs the whole chain on every photo in Desktop/door_v2, without the server and without
a recording: detector -> depth -> asker.answer("door_state"). Nothing is changed.
"""

import pathlib

from PIL import Image

import asker
import depth
import detector

FOLDER = pathlib.Path.home() / "Desktop" / "door_v2"

KIND = {"1": "closed", "2": "closed", "3": "closed", "4": "closed",
        "5": "doorway", "6": "doorway", "7": "doorway", "8": "doorway",
        "9": "open", "10": "open", "11": "open"}

photos = sorted((p for p in FOLDER.iterdir()
                 if p.suffix.lower() in (".jpg", ".jpeg", ".png") and p.is_file()),
                key=lambda p: int("".join(c for c in p.stem if c.isdigit()) or 0))

print("Model:", detector.MODEL_PATH, "\n")
for file in photos:
    photo = Image.open(file).convert("RGB")
    objects = detector.detect(photo)
    depth.add_distances(objects, depth.depth_map(photo))
    detector.update_hazards(objects)

    doors = [o["name"] for o in objects if o["name"].startswith("door")]
    print(f"{file.name:10s} ({KIND.get(file.stem, '?')})  model saw: {doors or '-'}")
    for lang in ("ar", "en"):
        print(f"    {lang}: {asker.answer('door_state', 'door', objects, None, None, lang)}")
