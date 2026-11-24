"""Step 4.2: run our model on real photos and see what it finds and what it misses.

    python eval_photos.py

Reads every photo in Desktop/va_photos, runs detector.py on it, writes a copy with
the boxes drawn into Desktop/va_photos/out, and prints two tables:
one line per photo, then one line per class. Everything also goes to eval_results.txt.

EXPECTED is what a person sees in each photo (written by hand). Only the classes we
actually have are listed: a fridge or a mirror is not one of our 18, so it is not counted.
"""

import pathlib
import time

from PIL import Image, ImageDraw

import depth
import detector

FOLDER = pathlib.Path.home() / "Desktop" / "uni_photos"
OUT = FOLDER / "out"

EXPECTED = {
    # Step 4.2b: the same test at the university, where the demo will happen.
    "01_whiteboard_room": ["chair", "chair"],
    "02_computer_lab_wide": ["table", "table", "table", "chair", "chair", "chair", "chair",
                             "chair", "chair", "chair"],
    "03_desk_computer": ["table", "table", "chair"],
    "04_blue_chairs": ["table", "chair", "chair", "chair", "chair"],
    "05_window_chairs": ["chair", "chair", "table"],
    "06_door_cabinet_high": ["door"],
    "07_room_door_board": ["door", "chair", "table"],
    "08_room_door_board2": ["door", "chair", "table"],
    "09_corridor_doors": ["door", "door", "door"],
    "10_desk_chairs_window": ["table", "table", "chair", "chair", "chair", "chair", "chair"],
    "11_classroom_desk": ["table", "table", "chair", "chair", "chair", "chair", "chair"],
    "12_lab_screen_desk": ["table", "table", "chair", "chair"],
}

COLOURS = {"stairs": (255, 80, 80), "door": (80, 200, 255), "chair": (120, 255, 120),
           "table": (255, 220, 80), "couch": (255, 140, 255), "person": (255, 255, 255)}

LINES = []


def say(line=""):
    print(line)
    LINES.append(line)


def draw(photo, objects, path):
    """Save a copy of the photo with a box and a name on every object found."""
    picture = photo.copy()
    pen = ImageDraw.Draw(picture)
    width, height = picture.size
    for o in objects:
        left, top, right, bottom = o["box"]
        box = (left * width, top * height, right * width, bottom * height)
        colour = COLOURS.get(o["name"], (255, 160, 0))
        pen.rectangle(box, outline=colour, width=max(3, width // 300))
        label = o["name"] + (f'  {o["distance_m"]} m' if o["distance_m"] else "")
        pen.text((box[0] + 6, max(0, box[1] - 22)), label, fill=colour)
    picture.save(path, quality=85)


OUT.mkdir(parents=True, exist_ok=True)
photos = sorted(p for p in FOLDER.iterdir() if p.suffix.lower() in (".jpg", ".jpeg", ".png"))
if not photos:
    print(f"No photos in {FOLDER}")
    raise SystemExit(1)

say("=" * 78)
say("Step 4.2 - nav_v1 on real photos")
say(time.strftime("%Y-%m-%d %H:%M") + f"   {len(photos)} photos")
say("=" * 78)

found_total = {}
expected_total = {}
missed_total = {}
extra_total = {}

for file in photos:
    photo = Image.open(file).convert("RGB")
    start = time.perf_counter()
    objects = detector.detect(photo)
    yolo_ms = round((time.perf_counter() - start) * 1000)

    dmap = depth.depth_map(photo)
    depth.add_distances(objects, dmap)
    detector.update_hazards(objects)
    draw(photo, objects, OUT / file.name)

    got = [o["name"] for o in objects]
    want = list(EXPECTED.get(file.stem, []))

    # Match what was found against what should be there, one for one.
    left_to_match = list(want)
    extra = []
    for name in got:
        if name in left_to_match:
            left_to_match.remove(name)
            found_total[name] = found_total.get(name, 0) + 1
        else:
            extra.append(name)
            extra_total[name] = extra_total.get(name, 0) + 1
    for name in want:
        expected_total[name] = expected_total.get(name, 0) + 1
    for name in left_to_match:
        missed_total[name] = missed_total.get(name, 0) + 1

    counted = lambda names: ", ".join(f"{n} x{names.count(n)}" if names.count(n) > 1 else n
                                      for n in sorted(set(names))) or "-"
    say(f"\n{file.stem}   ({yolo_ms} ms)")
    say(f"    should see : {counted(want)}")
    say(f"    found      : {counted(got)}")
    if left_to_match:
        say(f"    MISSED     : {counted(left_to_match)}")
    if extra:
        say(f"    WRONG      : {counted(extra)}")

say("\n" + "=" * 78)
say("Per class")
say("=" * 78)
say(f"{'class':10s} {'should see':>11s} {'found':>7s} {'missed':>7s} {'wrong':>7s}   recall")
for name in sorted(set(list(expected_total) + list(extra_total))):
    should = expected_total.get(name, 0)
    hit = found_total.get(name, 0)
    miss = missed_total.get(name, 0)
    wrong = extra_total.get(name, 0)
    recall = f"{hit / should * 100:5.0f}%" if should else "    -"
    say(f"{name:10s} {should:11d} {hit:7d} {miss:7d} {wrong:7d}   {recall}")

should = sum(expected_total.values())
hit = sum(found_total.values())
say(f"\nTotal: {hit} of {should} objects found "
    f"({hit / should * 100:.0f}%), {sum(extra_total.values())} wrong detections.")
say(f"\nThe photos with the boxes drawn are in: {OUT}")

pathlib.Path("eval_results.txt").write_text("\n".join(LINES), encoding="utf-8")
print("\nSaved to eval_results.txt")
