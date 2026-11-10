"""
Vision Assistant - AI server (steps 4.3–4.7 + 4.6)

/describe: YOLO (what + where), Depth Anything (how far) and EasyOCR (what a sign says).
/ask: Whisper turns the spoken question into text, then the same AI answers it.
Speed: depth runs on a small image and is reused while the scene does not move;
a sign is read once when it appears, and again only when the user taps.
Answers follow docs/api-contract.md, so nothing changes for the app.
"""

import io
import time

from fastapi import FastAPI, File, Form, HTTPException, Request, UploadFile
from fastapi.concurrency import run_in_threadpool
from fastapi.exceptions import RequestValidationError
from fastapi.responses import JSONResponse
from PIL import Image, UnidentifiedImageError

import asker
import depth
import detector
import listener
import reader

app = FastAPI(title="Vision Assistant server", version="1")

LANGUAGES = {"en", "ar", "fr"}
STILL = 0.04   # boxes moved less than 4% of the photo = the scene did not move

SIGN_SAYS = asker.SIGN_SAYS

# Per session: what was seen last, the last depth map, and the last sign text.
last_scene_of_session: dict[str, list] = {}
last_depth_of_session: dict[str, tuple] = {}     # session_id -> (objects, depth map)
last_sign_of_session: dict[str, str] = {}        # session_id -> text of the last sign read


# ---------------------------------------------------------------
# Warm-up: the first run of each model is always slow, so do it at
# startup, not on the user's first photo.
# ---------------------------------------------------------------
@app.on_event("startup")
def warm_up():
    blank = Image.new("RGB", (640, 480))
    detector.detect(blank)
    depth.depth_map(blank)
    reader.read_text(blank)
    listener.warm_up()
    print("YOLO + depth + OCR + Whisper ready")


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


def scene_is_still(before: list, now: list) -> bool:
    """Same objects, and no box moved or grew more than STILL: the user is not walking closer."""
    if not before or len(before) != len(now):
        return False
    key = lambda o: (o["name"], o["position"], o["box"][0])
    for a, b in zip(sorted(before, key=key), sorted(now, key=key)):
        if a["name"] != b["name"]:
            return False
        if any(abs(x - y) > STILL for x, y in zip(a["box"], b["box"])):
            return False
    return True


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

    # 1) YOLO: what + where
    yolo_start = time.perf_counter()
    objects = await run_in_threadpool(detector.detect, photo)
    yolo_ms = elapsed_ms(yolo_start)

    # 2) Depth: how far. Reused if nothing moved since the last photo (safe: a box that
    #    grows means the user walks closer, so depth runs again).
    depth_start = time.perf_counter()
    cached = last_depth_of_session.get(session_id)
    if cached and objects and scene_is_still(cached[0], objects):
        dmap = cached[1]
        depth_mode = "reused"
    else:
        dmap = await run_in_threadpool(depth.depth_map, photo)
        depth_mode = "run"
    depth_ms = elapsed_ms(depth_start)
    last_depth_of_session[session_id] = ([dict(o) for o in objects], dmap)

    depth.add_distances(objects, dmap)
    detector.update_hazards(objects)
    front = depth.closest_in_front(dmap)

    # 3) Signs: read once when a sign appears, and again every time the user taps.
    signs = [o for o in objects if o["name"] == "sign"]
    before = last_scene_of_session.get(session_id) or []
    sign_is_new = not any(name == "sign" for name, _ in before)
    ocr_ms = 0
    sign_text = None
    if signs and (sign_is_new or trigger == "tap"):
        ocr_start = time.perf_counter()
        await run_in_threadpool(reader.read_signs, photo, signs)
        ocr_ms = elapsed_ms(ocr_start)
        texts = [o["text"] for o in signs if o.get("text")]
        if texts:
            sign_text = " · ".join(texts)
            last_sign_of_session[session_id] = sign_text
    elif signs and session_id in last_sign_of_session:
        for o in signs:                          # keep the text in the objects, but don't say it again
            o["text"] = last_sign_of_session[session_id]

    signature = scene_signature(objects)
    scene_changed = before != signature
    last_scene_of_session[session_id] = signature

    text = detector.build_text(objects, language)
    if sign_text:
        text += " " + SIGN_SAYS[language].format(sign_text)

    total_ms = elapsed_ms(start)
    print(f"/describe ({trigger})  yolo {yolo_ms} ms · depth {depth_ms} ms ({depth_mode}) · "
          f"ocr {ocr_ms} ms · total {total_ms} ms")

    return {
        "text": text,
        "scene_changed": scene_changed,
        "alert": detector.build_alert(objects, language, front),
        "objects": objects,
        "timing_ms": {"yolo": yolo_ms, "depth": depth_ms, "ocr": ocr_ms, "total": total_ms},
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
    photo = open_photo(await image.read())
    sound = await audio.read()
    if not sound:
        raise error(400, "bad_audio", "The recording is empty.")

    # 1) Whisper: voice -> text (the app's language is a hint: much better for Arabic)
    whisper_start = time.perf_counter()
    try:
        question, _ = await run_in_threadpool(listener.transcribe, io.BytesIO(sound), language)
    except Exception:
        raise error(400, "bad_audio", "This recording could not be read.")
    whisper_ms = elapsed_ms(whisper_start)

    if not question:
        return {"question": "", "text": asker.NO_SPEECH[language], "understood": False,
                "reason": "no_speech", "timing_ms": {"whisper": whisper_ms, "total": elapsed_ms(start)}}

    intent, wanted = asker.understand(question)
    if intent is None:
        return {"question": question, "text": asker.NOT_UNDERSTOOD[language], "understood": False,
                "reason": "not_understood", "timing_ms": {"whisper": whisper_ms, "total": elapsed_ms(start)}}

    # 2) The same AI as /describe: what, where, how far (and the sign only if asked)
    vision_start = time.perf_counter()
    objects = await run_in_threadpool(detector.detect, photo)
    dmap = await run_in_threadpool(depth.depth_map, photo)
    depth.add_distances(objects, dmap)
    detector.update_hazards(objects)
    alert = detector.build_alert(objects, language, depth.closest_in_front(dmap))
    sign_text = None
    if intent == "sign":
        signs = [o for o in objects if o["name"] == "sign"]
        await run_in_threadpool(reader.read_signs, photo, signs)
        texts = [o["text"] for o in signs if o.get("text")]
        sign_text = " · ".join(texts) if texts else None
    vision_ms = elapsed_ms(vision_start)

    # 3) The answer
    text = asker.answer(intent, wanted, objects, alert, sign_text, language)
    total_ms = elapsed_ms(start)
    print(f"/ask  \"{question}\" -> {intent} {wanted or ''} · whisper {whisper_ms} ms · "
          f"vision {vision_ms} ms · total {total_ms} ms")

    return {
        "question": question,
        "text": text,
        "understood": True,
        "reason": None,
        "timing_ms": {"whisper": whisper_ms, "vision": vision_ms, "total": total_ms},
    }