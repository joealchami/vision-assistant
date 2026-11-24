"""Step 4.4 + 4.7: distance in meters with Depth Anything V2 (small, indoor), made fast.

Test alone:  python depth.py "C:\\path\\to\\photo.jpg"
"""
import os
import sys
import time

import numpy as np
import torch
from PIL import Image
from transformers import AutoImageProcessor, AutoModelForDepthEstimation

# "Metric" = gives real meters. Indoor version (rooms, corridors, stairs).
MODEL = "depth-anything/Depth-Anything-V2-Metric-Indoor-Small-hf"

# Step 4.7: the model's default input is 518 px. 266 px (a multiple of 14, as the model needs)
# has about 4x fewer pixels, so it runs about 4x faster. Meters stay good enough for "about 1.5 m".
DEPTH_SIZE = 266

# Step 7.4: on a real phone the model says 2.0 m for a chair that is 1.0 m away. Measured
# against a tape on four photos (1, 1.5, 2, 3 m): multiplying by 0.47 is the best single
# correction. Tested at 266, 350, 434 and 518 px and with the Outdoor model: none of them
# helped, so this is the model's own bias, not our resizing.
# It is a setting because another phone's camera may need another number:
#   PowerShell:  $env:DEPTH_SCALE="0.55"   before starting the server.
# Known limit: beyond about 2 m the model barely separates distances at all.
SCALE = float(os.getenv("DEPTH_SCALE", "0.47"))

processor = AutoImageProcessor.from_pretrained(MODEL)
model = AutoModelForDepthEstimation.from_pretrained(MODEL).eval()   # loaded once


def depth_map(image: Image.Image) -> np.ndarray:
    """One photo -> a grid of distances in meters (one number per pixel of the small image)."""
    inputs = processor(images=image, size={"height": DEPTH_SIZE, "width": DEPTH_SIZE},
                       return_tensors="pt")
    with torch.inference_mode():                     # no training: faster, less memory
        depth = model(**inputs).predicted_depth
    return depth.squeeze().cpu().numpy() * SCALE


def distance_of(depth: np.ndarray, box) -> float:
    """Distance of one object, from its box [left, top, right, bottom] (0..1)."""
    h, w = depth.shape
    left, top, right, bottom = box
    x1, x2 = int(left * w), max(int(right * w), int(left * w) + 1)
    y1, y2 = int(top * h), max(int(bottom * h), int(top * h) + 1)
    inside = depth[y1:y2, x1:x2]
    # 30th percentile: the closer part of the box, ignoring the background behind the object
    meters = float(np.percentile(inside, 30))
    return round(meters * 2) / 2          # round to 0.5 m: "about 1.5 meters"


def add_distances(objects: list, depth: np.ndarray) -> list:
    """Fill distance_m for every object YOLO found."""
    for o in objects:
        o["distance_m"] = distance_of(depth, o["box"])
    return objects


def closest_in_front(depth: np.ndarray) -> float:
    """Closest distance straight ahead, at chest height (not the floor at your feet).
    Used for 'something very close in front of you' even when YOLO finds nothing (a wall)."""
    h, w = depth.shape
    ahead = depth[h // 5: h // 2, w // 3: 2 * w // 3]
    return float(np.percentile(ahead, 10))


if __name__ == "__main__":
    import detector

    sys.stdout.reconfigure(encoding="utf-8")
    photo = Image.open(sys.argv[1]).convert("RGB")
    depth_map(photo)                      # warm-up
    start = time.time()
    depth = depth_map(photo)
    depth_ms = round((time.time() - start) * 1000)

    objects = add_distances(detector.detect(photo), depth)
    for o in objects:
        print(f"{o['name']:<14} {o['position']:<7} about {o['distance_m']} m")
    print(f"Closest straight ahead: {closest_in_front(depth):.1f} m")
    print(f"Depth time: {depth_ms} ms at {DEPTH_SIZE} px, scale {SCALE}")