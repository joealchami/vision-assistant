"""Step 4.11: is the photo usable at all?

A blind user cannot see that a finger is on the camera, that the room is dark,
or that the phone moved while the photo was taken.

check()        runs BEFORE YOLO: a dark or covered camera gets an answer in a few
               milliseconds instead of a wrong one.
looks_blurry() is used only when YOLO found nothing at all: then "hold the phone
               still" is the useful answer instead of "I don't see anything".
"""

import numpy as np
from PIL import Image, ImageFilter

SMALL = 256            # brightness is checked on a small grey copy: fast and enough
CROP = 512             # sharpness is checked on a centre square at the REAL size,
                       # because making a photo smaller also hides the blur
DARK = 40              # average brightness (0-255) under this = too dark
COVERED_DETAIL = 15    # almost no detail at all = a finger or a pocket on the camera
COVERED_LIGHT = 110    # ... and not bright: a finger on the lens is dim, a white wall is not
SOFT = 0.12            # blurring a sharp photo changes it a lot, a blurry one barely

ADVICE = {
    "covered": {
        "en": "Something is covering the camera. Move your hand and try again.",
        "ar": "في شي عم يغطّي الكاميرا. حرّك إيدك وجرّب مرّة تانية.",
        "fr": "Quelque chose couvre la caméra. Déplacez votre main et réessayez.",
    },
    "dark": {
        "en": "It is too dark. Check that nothing is on the camera, or turn on a light.",
        "ar": "الضو خافت كتير. تأكّد ما في شي عالكاميرا، أو شغّل الضو.",
        "fr": "Il fait trop sombre. Vérifiez que rien ne couvre la caméra, ou allumez la lumière.",
    },
    "blurry": {
        "en": "I can't make anything out. Hold the phone still and try again.",
        "ar": "ما قدرت ميّز شي. ثبّت التلفون وجرّب مرّة تانية.",
        "fr": "Je ne distingue rien. Tenez le téléphone immobile et réessayez.",
    },
}


def grey_copy(image):
    """A small grey version of the photo: brightness only, 256 x 256."""
    return np.asarray(image.convert("L").resize((SMALL, SMALL)), dtype=np.float32)


def detail_of(grey):
    """How much detail the photo has: the edges (Laplacian). A flat photo has none."""
    edges = (grey[:-2, 1:-1] + grey[2:, 1:-1] + grey[1:-1, :-2] + grey[1:-1, 2:]
             - 4 * grey[1:-1, 1:-1])
    return float(edges.var())


def centre(image):
    """The middle square of the photo, at its real size (never resized)."""
    width, height = image.size
    side = min(CROP, width, height)
    left, top = (width - side) // 2, (height - side) // 2
    return image.convert("L").crop((left, top, left + side, top + side))


def softness(image):
    """0 = very sharp, 1 = very blurry. Blurring a sharp photo changes it a lot."""
    middle = centre(image)
    sharp = detail_of(np.asarray(middle, dtype=np.float32))
    softer = detail_of(np.asarray(middle.filter(ImageFilter.GaussianBlur(1.2)), dtype=np.float32))
    return softer / max(sharp, 1e-6)


def check(image):
    """Before YOLO -> 'dark', 'covered', or None when the photo can be used."""
    grey = grey_copy(image)
    light = float(grey.mean())
    detail = detail_of(grey)
    if light < DARK:
        return "dark"
    if detail < COVERED_DETAIL and light < COVERED_LIGHT:
        return "covered"
    return None


def looks_blurry(image):
    """Only asked when YOLO found nothing: was the photo too blurry to see anything?"""
    return softness(image) > SOFT


if __name__ == "__main__":
    import sys
    photo = Image.open(sys.argv[1]).convert("RGB")
    grey = grey_copy(photo)
    print(f"light {grey.mean():.0f} (dark under {DARK}) · detail {detail_of(grey):.0f} "
          f"(covered under {COVERED_DETAIL}) · softness {softness(photo):.2f} (blurry over {SOFT})")
    print("problem:", check(photo) or ("blurry, if YOLO finds nothing" if looks_blurry(photo)
                                       else "none, the photo is good"))
