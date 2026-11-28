"""Step 6.15 (privacy): where are the faces in a photo?

/describe sends them to the phone ("faces"), and the phone blurs them before it
saves any picture (live watching, replay, session video). The server itself
still stores nothing.

1. YuNet (OpenCV's face detector): front, side and small faces, about 30 ms.
   Its model file (230 KB) is downloaded once, next to this file, on the
   first start: face_yunet.onnx (in .gitignore, like the other models).
2. Backup: OpenCV's classic face finders, if this OpenCV version has them.

If no face finder could run, find_faces() returns None: /describe then sends
"faces": null and the phone saves NO picture (never an unchecked face).

Test alone:  python faces.py "C:\\path\\to\\photo.jpg"
"""
import os
import sys
import time
import urllib.request

import cv2
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
YUNET_FILE = os.path.join(HERE, "face_yunet.onnx")
YUNET_URL = ("https://media.githubusercontent.com/media/opencv/opencv_zoo/main/models/"
             "face_detection_yunet/face_detection_yunet_2023mar.onnx")

_yunet = None
_classic = []


def _load():
    global _yunet, _classic
    try:
        if not os.path.exists(YUNET_FILE) or os.path.getsize(YUNET_FILE) < 100_000:
            print("Faces: downloading the YuNet model (230 KB, only once)...")
            urllib.request.urlretrieve(YUNET_URL, YUNET_FILE)
        _yunet = cv2.FaceDetectorYN.create(YUNET_FILE, "", (320, 320), 0.6, 0.3, 50)
        print("Faces: YuNet ready")
    except Exception as e:
        print(f"Faces: YuNet not available ({e})")
        _yunet = None
    folder = getattr(getattr(cv2, "data", None), "haarcascades", "")
    for name, mirrored in (("haarcascade_frontalface_default.xml", False),
                           ("haarcascade_profileface.xml", False),
                           ("haarcascade_profileface.xml", True)):
        path = os.path.join(folder, name)
        if os.path.exists(path):
            _classic.append((cv2.CascadeClassifier(path), mirrored))
    if _classic:
        print(f"Faces: {len(_classic)} classic finders as backup")


_load()  # once, when the server starts


def find_faces(photo):
    """photo: a PIL image. -> [[left, top, right, bottom], ...] as fractions (0..1),
    or None if no face finder could run."""
    if _yunet is None and not _classic:
        return None
    rgb = np.array(photo.convert("RGB"))
    h, w = rgb.shape[:2]
    faces = []
    try:
        if _yunet is not None:
            _yunet.setInputSize((w, h))
            _, found = _yunet.detect(cv2.cvtColor(rgb, cv2.COLOR_RGB2BGR))
            for f in (found if found is not None else []):
                x, y, fw, fh = (float(v) for v in f[:4])
                faces.append([x / w, y / h, (x + fw) / w, (y + fh) / h])
        if _classic:
            gray = cv2.equalizeHist(cv2.cvtColor(rgb, cv2.COLOR_RGB2GRAY))  # also in a dark room
            smallest = max(18, int(min(w, h) * 0.04))
            for finder, mirrored in _classic:
                picture = cv2.flip(gray, 1) if mirrored else gray
                for (x, y, fw, fh) in finder.detectMultiScale(picture, scaleFactor=1.1, minNeighbors=4,
                                                              minSize=(smallest, smallest)):
                    if mirrored:
                        x = w - x - fw
                    faces.append([x / w, y / h, (x + fw) / w, (y + fh) / h])
    except Exception as e:
        print(f"Faces: check failed ({e})")
        return None
    return [[round(min(max(v, 0.0), 1.0), 4) for v in f] for f in faces]


if __name__ == "__main__":
    from PIL import Image
    start = time.perf_counter()
    result = find_faces(Image.open(sys.argv[1]))
    print(f"{len(result or [])} faces in {round((time.perf_counter() - start) * 1000)} ms: {result}")
