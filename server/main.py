"""
Vision Assistant - AI server (step 4.4)

/describe uses the real AI: YOLO (what + where) and Depth Anything (how far).
/ask is still fake: Whisper + answers come in step 4.6.
Answers follow docs/api-contract.md, so nothing changes for the app.
"""

import io
import time

from fastapi import FastAPI, File, Form, HTTPException, Request, UploadFile
from fastapi.concurrency import run_in_threadpool
from fastapi.exceptions import RequestValidationError
from fastapi.responses import JSONResponse
from PIL import Image, UnidentifiedImageError

import depth
import detector

app = FastAPI(title="Vision Assistant server", version="1")

LANGUAGES = {"en", "ar", "fr"}

# Fake answer for /ask (Whisper + the caption model go here in step 4.6).
FAKE_ANSWER = {
    "question": {
        "en": "Where is the door?",
        "ar": "أين الباب؟",
        "fr": "Où est la porte ?",
    },
    "text": {
        "en": "The door is on your right, about 3 meters away.",
        "ar": "الباب على يمينك، على بعد 3 أمتار تقريبًا.",
        "fr": "La porte est à votre droite, à environ 3 mètres.",
    },
}

# Remembers what was seen last in each session, to fill "scene_changed".
last_scene_of_session: dict[str, list] = {}


# ---------------------------------------------------------------
# Warm-up: the first run of each model is always slow, so do it at
# startup, not on the user's first photo.
# ---------------------------------------------------------------
@app.on_event("startup")
def warm_up():
    blank = Image.new("RGB", (640, 480))
    detector.detect(blank)
    depth.depth_map(blank)
    print("YOLO + depth ready")


# ---------------------------------------------------------------
# Errors in the contract format: {"error": "...", "message": "..."}
# ---------------------------------------------------------------
def error(status: int, code: str, message: str) -> HTTPException:
    return HTTPException(status_code=status, detail={"error": code, "message": message})


@app.exception_handler(HTTPException)
async def http_error_handler(request: Request, exc: HTTPException):
    return JSONResponse(status_code=exc.status_code, content=exc.detail)


@app.exception_handler(RequestValidationError)
async def missing_field_handler(request: Request, exc: RequestValidationError):
    # FastAPI's default is 422; the contract says 400.
    return JSONResponse(
        status_code=400,
        content={"error": "bad_request", "message": "A required field is missing or wrong."},
    )


def check_language(language: str) -> None:
    if language not in LANGUAGES:
        raise error(400, "unknown_language", f"Language must be one of {sorted(LANGUAGES)}.")


def elapsed_ms(start: float) -> int:
    return round((time.perf_counter() - start) * 1000)


def open_photo(data: bytes) -> Image.Image:
    """Bytes from the phone -> a picture the models can read."""
    if not data:
        raise error(400, "bad_image", "The photo is empty.")
    try:
        return Image.open(io.BytesIO(data)).convert("RGB")
    except UnidentifiedImageError:
        raise error(400, "bad_image", "This is not a photo (JPEG or PNG).")


def scene_signature(objects: list) -> list:
    """What is where, e.g. [('chair','left'), ('table','center')]. Used for scene_changed."""
    return sorted((o["name"], o["position"]) for o in objects)


# ---------------------------------------------------------------
# Endpoints
# ---------------------------------------------------------------
@app.get("/health")
def health():
    return {"status": "ok"}


@app.post("/describe")
async def describe(
    image: UploadFile = File(...),
    language: str = Form(...),
    session_id: str = Form(...),
    trigger: str = Form("auto"),
):
    start = time.perf_counter()
    check_language(language)
    photo = open_photo(await image.read())

    # Real AI: YOLO (what + where), then depth (how far).
    # Separate thread = the server stays responsive while the models work.
    yolo_start = time.perf_counter()
    objects = await run_in_threadpool(detector.detect, photo)
    yolo_ms = elapsed_ms(yolo_start)

    depth_start = time.perf_counter()
    dmap = await run_in_threadpool(depth.depth_map, photo)
    depth_ms = elapsed_ms(depth_start)

    depth.add_distances(objects, dmap)
    detector.update_hazards(objects)
    front = depth.closest_in_front(dmap)

    signature = scene_signature(objects)
    scene_changed = last_scene_of_session.get(session_id) != signature
    last_scene_of_session[session_id] = signature

    return {
        "text": detector.build_text(objects, language),
        "scene_changed": scene_changed,
        "alert": detector.build_alert(objects, language, front),
        "objects": objects,
        "timing_ms": {"yolo": yolo_ms, "depth": depth_ms, "total": elapsed_ms(start)},
    }


@app.post("/ask")
async def ask(
    image: UploadFile = File(...),
    audio: UploadFile = File(...),
    language: str = Form(...),
    session_id: str = Form(...),
):
    start = time.perf_counter()
    check_language(language)

    if not await image.read():
        raise error(400, "bad_image", "The photo is empty.")
    if not await audio.read():
        raise error(400, "bad_audio", "The recording is empty.")

    # Still fake (Whisper + the caption model go here in step 4.6).
    return {
        "question": FAKE_ANSWER["question"][language],
        "text": FAKE_ANSWER["text"][language],
        "understood": True,
        "reason": None,
        "timing_ms": {"total": elapsed_ms(start)},
    }