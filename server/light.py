"""Step 4.12: what colour is the traffic light?

YOLO finds the traffic light and says where it is, but not whether it is red or
green. This reads the colour of the lamp that is lit inside YOLO's box.

It only reports what the light shows. It never says "cross now": the light may be
for cars, not for people, so the decision stays with the user.
"""

import numpy as np
from PIL import Image

INSIDE_X = 0.15    # the dark housing is on the LEFT and RIGHT of the lamps: skip it
INSIDE_Y = 0.05    # but barely from the top and bottom, where the red and green lamps are
SATURATION = 140   # a lit lamp is a strong colour (0-255), not grey metal or a wall
BRIGHTNESS = 200   # ... and really bright
MIN_LIT = 0.005    # the lamp must fill at least this much of the box (0.5%)
MIN_SHARE = 0.6    # ... and most of the lit pixels must agree on the colour

NAMES = {
    "red": {"en": "red", "ar": "أحمر", "fr": "rouge"},
    "yellow": {"en": "yellow", "ar": "أصفر", "fr": "orange"},
    "green": {"en": "green", "ar": "أخضر", "fr": "vert"},
}
SAYS = {
    "en": "The traffic light is {}.",
    "ar": "إشارة السير {}.",
    "fr": "Le feu est {}.",
}


def hue_name(degrees):
    """A hue in degrees (0-360) -> the name of the lamp, or None if it is no lamp colour."""
    if degrees < 20 or degrees > 340:
        return "red"
    if degrees < 70:
        return "yellow"
    if degrees < 180:
        return "green"
    return None


def colour_of(image, box):
    """box = (left, top, right, bottom) as fractions of the photo -> 'red', 'yellow',
    'green', or None when no lamp is clearly lit."""
    width, height = image.size
    left, top, right, bottom = box
    dx, dy = (right - left) * INSIDE_X, (bottom - top) * INSIDE_Y
    part = image.convert("RGB").crop((
        int((left + dx) * width), int((top + dy) * height),
        int((right - dx) * width), int((bottom - dy) * height)))
    if part.size[0] < 3 or part.size[1] < 3:
        return None

    hsv = np.asarray(part.convert("HSV"), dtype=np.int16)
    hue, saturation, value = hsv[:, :, 0], hsv[:, :, 1], hsv[:, :, 2]
    lit = (saturation > SATURATION) & (value > BRIGHTNESS)
    if float(lit.mean()) < MIN_LIT or int(lit.sum()) < 10:
        return None                        # no lamp bright enough: better to say nothing

    # Count the lit pixels of each lamp colour and keep the biggest group.
    degrees = hue[lit].astype(np.float32) * 360.0 / 255.0
    counts = {}
    for d in degrees:
        name = hue_name(float(d))
        if name:
            counts[name] = counts.get(name, 0) + 1
    if not counts:
        return None
    best = max(counts, key=counts.get)
    return best if counts[best] / sum(counts.values()) >= MIN_SHARE else None


def add_colours(image, objects):
    """Adds o['color'] to every traffic light YOLO found."""
    for o in objects:
        if o["name"] == "traffic light":
            o["color"] = colour_of(image, o["box"])
    return objects


def says(colour, lang):
    """'The traffic light is red.' in the three languages."""
    return SAYS[lang].format(NAMES[colour][lang])


if __name__ == "__main__":
    import sys
    photo = Image.open(sys.argv[1]).convert("RGB")
    box = (0.0, 0.0, 1.0, 1.0)            # the whole photo, for a test crop
    if len(sys.argv) > 2:
        box = tuple(float(x) for x in sys.argv[2:6])
    colour = colour_of(photo, box)
    print("colour:", colour or "not sure")
    if colour:
        for lang in ("en", "ar", "fr"):
            print(" ", says(colour, lang))
