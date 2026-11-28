"""Step 6.16: improve poor photos BEFORE the AI looks at them.

The doctor's PDF: "Use image processing to pick good frames, IMPROVE POOR ONES and read
text" (objective) and "Image pre-processing: improving blurry or dark images before
analysis" (bonus).

  dim photo          -> brighter (gamma) + local contrast (CLAHE on the L channel)
  flat photo         -> local contrast (CLAHE)
  slightly blurry    -> sharper (unsharp mask)
  good photo         -> untouched

A photo that quality.check() calls "dark" is RESCUED when it can be: brightened, then
checked again. Only an (almost) black photo still gets the advice "it is too dark".

Test alone:  python enhance.py "C:\\path\\to\\photo.jpg"   (writes photo_improved.jpg)
"""
import math
import sys

import cv2
import numpy as np
from PIL import Image, ImageFilter

import quality

DIM = 95              # average brightness (0-255) under this: brighten
TARGET = 115          # ... towards this average
FLAT = 40             # contrast (standard deviation) under this: more local contrast
SLIGHTLY_SOFT = 0.07  # softness over this: sharpen (quality.SOFT = 0.12 means "blurry")
RESCUE = 12           # a "dark" photo brighter than this is worth rescuing; under it, it is black

_clahe = cv2.createCLAHE(clipLimit=2.0, tileGridSize=(8, 8))


def brightness(photo):
    return float(quality.grey_copy(photo).mean())


def improve(photo):
    """-> (improved photo, [what was done]). A good photo comes back untouched."""
    rgb = np.asarray(photo.convert("RGB"))
    grey = cv2.cvtColor(rgb, cv2.COLOR_RGB2GRAY)
    light, contrast = float(grey.mean()), float(grey.std())
    done = []
    out = rgb

    if light < DIM:
        # gamma so that the average moves from `light` towards TARGET
        gamma = math.log(TARGET / 255) / math.log(max(light, 1) / 255)
        gamma = min(1.0, max(0.4, gamma))
        table = (np.linspace(0, 1, 256) ** gamma * 255).astype(np.uint8)
        out = cv2.LUT(out, table)
        out = cv2.bilateralFilter(out, 5, 30, 30)  # a dark photo is noisy: smooth it a little
        done.append(f"brighter (gamma {gamma:.2f})")

    if light < DIM or contrast < FLAT:
        l, a, b = cv2.split(cv2.cvtColor(out, cv2.COLOR_RGB2LAB))
        out = cv2.cvtColor(cv2.merge((_clahe.apply(l), a, b)), cv2.COLOR_LAB2RGB)
        done.append("contrast")

    image = Image.fromarray(out) if done else photo.convert("RGB")
    soft = quality.softness(image)
    if soft > SLIGHTLY_SOFT:
        strength = 160 if soft > quality.SOFT else 110
        image = image.filter(ImageFilter.UnsharpMask(radius=2, percent=strength, threshold=3))
        done.append("sharper")
    return image, done


def usable(photo):
    """quality.check() + improve() together, for /describe, /ask and /command.
    -> (photo to use, problem or None, [what was improved])."""
    problem = quality.check(photo)
    if problem == "covered":
        return photo, problem, []                     # a finger on the lens: nothing to improve
    if problem == "dark" and brightness(photo) < RESCUE:
        return photo, problem, []                     # black: really too dark
    better, done = improve(photo)
    if problem == "dark":
        if quality.check(better):
            return photo, problem, []                 # could not be rescued
        done = ["rescued from dark"] + done
    return better, None, done


if __name__ == "__main__":
    original = Image.open(sys.argv[1]).convert("RGB")
    result, problem, done = usable(original)
    print(f"brightness {brightness(original):.0f} -> {brightness(result):.0f} · "
          f"problem: {problem or 'none'} · improved: {', '.join(done) or 'nothing (good photo)'}")
    result.save(sys.argv[1].rsplit(".", 1)[0] + "_improved.jpg", quality=90)
