"""Step 7.4: the meters are wrong. Which depth model reads them best?

    python calibrate.py

Reads Desktop/dist_photos: photos of the SAME chair from measured distances, named
after the real distance (1m.jpg, 1.5m.jpg, ...).

The size of the photo turned out not to be the problem: at every size the model gives
almost the same number for 2 m and for 3 m. So this now compares the two Depth Anything
metric models. Ours is the Indoor one, but the room is big and bright with large windows,
which may be closer to what the Outdoor one was trained on.

The first run of a new model downloads it (about 100 MB).
"""

import pathlib
import time

import numpy as np
import torch
from PIL import Image
from transformers import AutoImageProcessor, AutoModelForDepthEstimation

import detector

FOLDER = pathlib.Path.home() / "Desktop" / "dist_photos"
SIDE = 266                     # what the server uses; size was shown not to matter

MODELS = [
    ("indoor  (ours)", "depth-anything/Depth-Anything-V2-Metric-Indoor-Small-hf"),
    ("outdoor", "depth-anything/Depth-Anything-V2-Metric-Outdoor-Small-hf"),
]


def to_14(value):
    return max(14, int(round(value / 14)) * 14)


def smaller(image, side):
    width, height = image.size
    if width <= height:
        return image.resize((side, to_14(side * height / width)))
    return image.resize((to_14(side * width / height), side))


def measure(dmap, box):
    h, w = dmap.shape
    left, top, right, bottom = box
    x1, x2 = int(left * w), max(int(right * w), int(left * w) + 1)
    y1, y2 = int(top * h), max(int(bottom * h), int(top * h) + 1)
    return float(np.percentile(dmap[y1:y2, x1:x2], 30))


photos = sorted(FOLDER.glob("*.jpg"), key=lambda p: float(p.stem.replace("m", "")))
if not photos:
    print(f"No photos in {FOLDER}")
    raise SystemExit(1)

# Find the chair once per photo, so both models read exactly the same box.
shots, reals = [], []
for file in photos:
    image = Image.open(file).convert("RGB")
    chairs = [o for o in detector.detect(image) if o["name"] in ("chair", "couch")]
    area = lambda o: (o["box"][2] - o["box"][0]) * (o["box"][3] - o["box"][1])
    box = max(chairs, key=area)["box"] if chairs else (0.35, 0.35, 0.65, 0.75)
    shots.append((smaller(image, SIDE), box))
    reals.append(float(file.stem.replace("m", "")))

real = np.array(reals)
print(f"\n{'model':16s} " + " ".join(f"{r:>6.1f}m" for r in reals)
      + "    scale   error   2m vs 3m   time")
print("-" * 84)

for title, name in MODELS:
    try:
        processor = AutoImageProcessor.from_pretrained(name)
        model = AutoModelForDepthEstimation.from_pretrained(name).eval()
    except Exception as problem:
        print(f"{title:16s} could not be loaded: {problem}")
        continue

    start = time.perf_counter()
    got = []
    for small, box in shots:
        inputs = processor(images=small, do_resize=False, return_tensors="pt")
        with torch.inference_mode():
            out = model(**inputs).predicted_depth
        got.append(measure(out.squeeze().cpu().numpy(), box))
    ms = round((time.perf_counter() - start) * 1000 / len(shots))

    got = np.array(got)
    scale = float((got * real).sum() / (got * got).sum())
    error = float(np.abs(got * scale - real).mean())
    gap = got[-1] - got[-2] if len(got) >= 2 else 0        # does 3 m read farther than 2 m?
    print(f"{title:16s} " + " ".join(f"{g:7.2f}" for g in got)
          + f"   x{scale:5.2f}  {error:5.2f} m  {gap:+8.2f}  {ms:4d} ms")

print("\n'2m vs 3m' should be clearly positive: the farther photo must read farther.")
print("The better model has the smaller error AND a real gap between 2 m and 3 m.")
