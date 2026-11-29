"""Does a bigger photo help YOLO see far things? (step 7.5)

    python try_size.py

Step 4.7 shrank the photo to 416 px to go faster. A far object then becomes only a few
pixels wide, which may be why doors at the end of a corridor are missed.

This runs nav_v1 at several sizes on the same photos and prints what it finds and how
long it takes. Nothing in the server is changed.
"""

import pathlib
import time

from ultralytics import YOLO

import detector

FOLDERS = [pathlib.Path.home() / "Desktop" / "door_test",
           pathlib.Path.home() / "Desktop" / "uni_photos"]
SIZES = [416, 640, 960]
CONF = 0.25            # a little under our 0.30, to see what is just below the bar

photos = []
for folder in FOLDERS:
    if folder.exists():
        photos += sorted(p for p in folder.iterdir()
                         if p.suffix.lower() in (".jpg", ".jpeg", ".png") and p.is_file())
if not photos:
    print("No photos. Expected them in:", *FOLDERS, sep="\n  ")
    raise SystemExit(1)

model = YOLO(detector.MODEL_PATH)
total_ms = {size: 0 for size in SIZES}

for file in photos:
    print(f"\n{file.name}")
    for size in SIZES:
        start = time.perf_counter()
        result = model(str(file), imgsz=size, conf=CONF, verbose=False)[0]
        ms = round((time.perf_counter() - start) * 1000)
        total_ms[size] += ms
        found = ", ".join(f"{result.names[int(b.cls)]} {float(b.conf):.2f}"
                          for b in result.boxes) or "-"
        print(f"    {size:4d} px ({ms:4d} ms) : {found}")

print("\n" + "=" * 60)
for size in SIZES:
    print(f"{size:4d} px : {round(total_ms[size] / len(photos)):4d} ms per photo on average")
print("\nLook at the door_test photos (the corridor): does a bigger size find the door?")
print("And check the time: /describe must stay well under 5 seconds.")
