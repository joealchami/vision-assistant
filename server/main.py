"""
Vision Assistant - AI server (FAKE version, step 2)

Answers exactly like docs/api-contract.md, but with made-up scenes.
Joe's app can connect to it now. In step 4 the fake scenes are
replaced by the real AI (YOLO + depth + caption), and nothing
changes for the app.
"""

import random
import time

from fastapi import FastAPI, File, Form, HTTPException, Request, UploadFile
from fastapi.exceptions import RequestValidationError
from fastapi.responses import JSONResponse

app = FastAPI(title="Vision Assistant server (fake)", version="1")

LANGUAGES = {"en", "ar", "fr"}

# ---------------------------------------------------------------
# Fake scenes. "weight" = how often each one is picked.
# ---------------------------------------------------------------
SCENES = [
    {
        "weight": 6,
        "text": {
            "en": "In front of you: 1 table and 5 chairs. A chair is about 1 meter to your left.",
            "ar": "أمامك طاولة واحدة و5 كراسٍ. يوجد كرسي على يسارك على بعد متر واحد تقريبًا.",
            "fr": "Devant vous : 1 table et 5 chaises. Une chaise est à environ 1 mètre à votre gauche.",
        },
        "alert": None,
        "objects": [
            {"name": "Chair", "position": "left", "distance_m": 1.0,
             "box": [0.08, 0.45, 0.26, 0.85], "hazard": False},
            {"name": "Table", "position": "center", "distance_m": 2.0,
             "box": [0.30, 0.42, 0.70, 0.70], "hazard": False},
        ],
    },
    {
        "weight": 3,
        "text": {
            "en": "A door on your right, about 3 meters away. The path is clear.",
            "ar": "يوجد باب على يمينك على بعد 3 أمتار تقريبًا. الطريق خالٍ.",
            "fr": "Une porte à votre droite, à environ 3 mètres. Le chemin est libre.",
        },
        "alert": None,
        "objects": [
            {"name": "Door", "position": "right", "distance_m": 3.0,
             "box": [0.62, 0.15, 0.90, 0.90], "hazard": False},
        ],
    },
    {
        "weight": 1,
        "text": {
            "en": "Stairs going down in front of you.",
            "ar": "يوجد درج نازل أمامك.",
            "fr": "Un escalier qui descend devant vous.",
        },
        "alert": {
            "level": "stop",
            "text": {
                "en": "Stop. Stairs going down, about 1 meter ahead.",
                "ar": "توقّف. يوجد درج نازل أمامك على بعد متر واحد تقريبًا.",
                "fr": "Arrêtez-vous. Un escalier descend, à environ 1 mètre devant vous.",
            },
        },
        "objects": [
            {"name": "Stairs", "position": "center", "distance_m": 1.0,
             "box": [0.10, 0.55, 0.90, 0.95], "hazard": True},
        ],
    },
]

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

# Remembers the last scene of each session, to fill "scene_changed".
last_scene_of_session: dict[str, int] = {}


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

    photo = await image.read()
    if not photo:
        raise error(400, "bad_image", "The photo is empty.")

    # Pick a fake scene (the real AI goes here in step 4).
    index = random.choices(range(len(SCENES)), weights=[s["weight"] for s in SCENES])[0]
    scene = SCENES[index]

    scene_changed = last_scene_of_session.get(session_id) != index
    last_scene_of_session[session_id] = index

    alert = None
    if scene["alert"] is not None:
        alert = {"level": scene["alert"]["level"], "text": scene["alert"]["text"][language]}

    return {
        "text": scene["text"][language],
        "scene_changed": scene_changed,
        "alert": alert,
        "objects": scene["objects"],
        "timing_ms": {"total": elapsed_ms(start)},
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

    # Fake answer (Whisper + the caption model go here in step 4).
    return {
        "question": FAKE_ANSWER["question"][language],
        "text": FAKE_ANSWER["text"][language],
        "understood": True,
        "reason": None,
        "timing_ms": {"total": elapsed_ms(start)},
    }