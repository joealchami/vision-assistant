"""
Vision Assistant - AI server (steps 4.3–4.8)

/describe: YOLO (what + where), Depth Anything (how far) and EasyOCR (what a sign says).
/ask: Whisper turns the spoken question into text, then the same AI answers it.
Speed: depth runs on a small image and is reused while the scene does not move.
Signs are read in the BACKGROUND: /describe answers at once ("Reading the sign…"),
and the next photo says what the sign says. /ask reuses what was read.
Memory (4.8): the last sign read is remembered for the whole session, so the user can
walk away and still ask "what did the sign say?".
Answers follow docs/api-contract.md, so nothing changes for the app.
"""

import asyncio
import io
import os
import threading
import time
from typing import Optional

from fastapi import FastAPI, File, Form, HTTPException, Request, UploadFile
from fastapi.concurrency import run_in_threadpool
from fastapi.exceptions import RequestValidationError
from fastapi.responses import HTMLResponse, JSONResponse, Response
from PIL import Image, UnidentifiedImageError

import asker
import commands
import depth
import detector
import enhance
import faces as face_finder
import light
import listener
import memory
import memory_page
import stream_page
try:                       # step 6.20: live video (WebRTC). Without aiortc, the rest still works.
    import stream
except ImportError as _e:
    stream = None
    _STREAM_MISSING = str(_e)
import quality
import reader
import translator
import vlm

app = FastAPI(title="Vision Assistant server", version="1")

LANGUAGES = {"en", "ar", "fr"}
STILL = 0.04       # boxes moved less than 4% of the photo = the scene did not move
MEMORY = 4           # how many recent photos a session remembers (step 7.3; 3 -> 4 in 7.5,
                     # a closed door was still flickering on the real phone)
SEEN_AT_LEAST = 2    # an object in this many of them is kept even when this photo misses it
SAME_BOX = 0.15      # two boxes whose centres are this close are the same object
SAME_SIGN = 0.10   # a sign box within 10% of the last one = the same sign

SIGN_SAYS = asker.SIGN_SAYS
READING = {"en": "Reading the sign…", "ar": "عم إقرا اليافطة…", "fr": "Je lis le panneau…"}

# Per session: what was seen last, the last depth map, and the signs.
SURE_WHEN_BLURRY = 0.50   # on a shaky photo, only objects YOLO is this sure about (step 7.5)

last_text_of_session: dict[str, str] = {}        # what was said last, so we don't repeat it
recent_of_session: dict[str, list] = {}          # session_id -> the last MEMORY detections
last_scene_of_session: dict[str, list] = {}
last_depth_of_session: dict[str, tuple] = {}     # session_id -> (objects, depth map)
last_sign_of_session: dict[str, tuple] = {}      # session_id -> (sign box, text read, when)
last_asked_of_session: dict[str, str] = {}       # session_id -> the object asked about (4.16)
last_page_of_session: dict[str, str] = {}        # session_id -> text read from a paper (4.13)
page_not_said_yet: set[str] = set()              # sessions with a paper read but not spoken yet
reading_page: set[str] = set()                   # sessions whose paper is being read right now
reading_now: set[str] = set()                    # sessions whose sign is being read right now
not_said_yet: set[str] = set()                   # sessions with a sign read but not spoken yet
background_tasks: set = set()                    # keeps the background readings alive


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
    # Step 6.18: the meaning model loads in the background (the server answers meanwhile).
    threading.Thread(target=memory.load_model, daemon=True).start()
    # Step 6.19: the vision-language model too (VLM=off in the environment to switch it off).
    if os.environ.get("VLM", "on").lower() != "off":
        threading.Thread(target=vlm.load_model, daemon=True).start()
        threading.Thread(target=translator.load_models, daemon=True).start()   # step 6.20d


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


def same_object(one, other) -> bool:
    """The same thing in two photos: same name, and the middle of the box barely moved."""
    if one["name"] != other["name"]:
        return False
    middle = lambda o: ((o["box"][0] + o["box"][2]) / 2, (o["box"][1] + o["box"][3]) / 2)
    (x1, y1), (x2, y2) = middle(one), middle(other)
    return abs(x1 - x2) <= SAME_BOX and abs(y1 - y2) <= SAME_BOX


def steady(session_id: str, objects: list) -> list:
    """Step 7.3: YOLO finds a chair in one photo and misses it in the next, so the user hears
    "a chair", then "nothing", then "a chair". An object that was in at least SEEN_AT_LEAST of
    the last MEMORY photos is kept even when this photo misses it.

    Only what YOLO really saw is remembered, so an object brought back survives one photo and
    then goes: it can never become a ghost that stays for ever."""
    history = recent_of_session.get(session_id, [])
    kept = list(objects)
    if len(history) >= SEEN_AT_LEAST:
        for candidate in history[-1]:
            times = sum(1 for photo in history if any(same_object(candidate, o) for o in photo))
            if times >= SEEN_AT_LEAST and not any(same_object(candidate, o) for o in kept):
                back = dict(candidate)
                back["remembered"] = True          # the app can ignore this field
                kept.append(back)
    recent_of_session[session_id] = (history + [[dict(o) for o in objects]])[-MEMORY:]
    return kept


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


def known_sign(session_id: str, signs: list):
    """The text already read for this sign, if one of these signs is where the last one was."""
    last = last_sign_of_session.get(session_id)
    if not last:
        return None
    box, text, _ = last
    for o in signs:
        if all(abs(x - y) <= SAME_SIGN for x, y in zip(o["box"], box)):
            return text
    return None


def last_sign(session_id: str):
    """Step 4.8: the last sign read in this session, even if it is not in the photo any more.
    -> (text, seconds ago) or None."""
    last = last_sign_of_session.get(session_id)
    if not last:
        return None
    _, text, when = last
    return text, time.time() - when


async def read_and_remember(session_id: str, photo, signs: list):
    """Read the signs (OCR) and remember the result for this session. Returns the text."""
    await run_in_threadpool(reader.read_signs, photo, signs)
    texts = [o["text"] for o in signs if o.get("text")]
    text = " · ".join(texts) if texts else None
    if text:
        last_sign_of_session[session_id] = (signs[0]["box"], text, time.time())
        faces_found = await run_in_threadpool(face_finder.find_faces, photo)   # step 6.18b
        await run_in_threadpool(memory.remember_text, session_id, photo, text, faces_found,
                                [dict(o) for o in signs], "A sign.")
    return text


async def read_in_background(session_id: str, photo, signs: list):
    """Read the sign while /describe has already answered; the next photo will say it."""
    try:
        text = await read_and_remember(session_id, photo, [dict(o) for o in signs])
        if text:
            not_said_yet.add(session_id)
    finally:
        reading_now.discard(session_id)


READING_PAGE = {"en": "Reading the paper…", "ar": "عم إقرا الورقة…",
                "fr": "Je lis le papier…"}


async def read_page_in_background(session_id: str, photo):
    """Step 4.13: reading a whole page takes 7-10 s, far over the 8 s limit of /ask.
    So /ask answers at once with "Reading the paper…" and the next photo says the text,
    exactly like a sign."""
    try:
        text = await run_in_threadpool(reader.read_text, photo)
        # Step 6.18b: also when NOTHING was read, so the user hears "I can't read anything"
        # instead of silence.
        last_page_of_session[session_id] = text or ""
        page_not_said_yet.add(session_id)
        print(f"paper read: {text!r}" if text else "paper read: nothing could be read")
        if text:
            faces_found = await run_in_threadpool(face_finder.find_faces, photo)
            await run_in_threadpool(memory.remember_text, session_id, photo, text, faces_found,
                                    [], "A paper (read on request).", False)
    finally:
        reading_page.discard(session_id)


def start_reading_page(session_id: str, photo):
    reading_page.add(session_id)
    task = asyncio.create_task(read_page_in_background(session_id, photo))
    background_tasks.add(task)
    task.add_done_callback(background_tasks.discard)


# ---------------------------------------------------------------
# Step 6.19b: the vision-language model (vlm.py) for what the rules cannot answer.
# ---------------------------------------------------------------
VLM_INLINE_UNTIL = 4.5   # s since the request started. Later, waiting ~4 s more for the VLM
                         # could pass the phone's 10 s limit: the answer then comes with the next
                         # description (like a paper being read), and the phone says "Let me look closer…".
LOOKING = "Let me look closer…"  # translated for Arabic and French (translator.py, step 6.20d)
vlm_answer_of_session: dict[str, str] = {}       # session_id -> a VLM answer not said yet
vlm_working: set[str] = set()                    # sessions whose VLM answer is being written


def vlm_problem(language: str):
    """None when the VLM can be used, else why not (printed in the server log).
    Step 6.20d: every language (Arabic and French go through English, translator.py)."""
    if language not in LANGUAGES:
        return f"language {language}"
    if not vlm.ready():
        return f"model {vlm.status()['state']}"
    return None


async def _vlm_text(photo, question: str, language: str, objects: list, wait: float):
    """question: in ENGLISH (the VLM's language). -> the answer in the user's language."""
    seen = [f"{o['name']} {o.get('position') or ''}".strip() for o in objects[:5]]
    text, seconds = await run_in_threadpool(vlm.answer, photo, question, seen, wait)
    if not text:
        print(f"VLM  \"{question}\" skipped: busy with another answer")
        return None
    sure = text == vlm.UNSURE or not (asker.weak(objects) or await run_in_threadpool(quality.looks_blurry, photo))
    said = await run_in_threadpool(translator.to_language, text, language)     # step 6.20d
    print(f"VLM  \"{question}\" -> \"{text}\"{'' if said == text else f' -> [{language}] \"{said}\"'}"
          f" · {seconds * 1000:.0f} ms")
    # Weak evidence (a blurry photo, or YOLO unsure): say so (doctor's rule, like step 6.16).
    return said if sure else asker.unsure(said, language)


async def _vlm_in_background(session_id: str, photo, question: str, language: str, objects: list):
    try:
        text = await _vlm_text(photo, question, language, objects, wait=6.0)
        if text:
            vlm_answer_of_session[session_id] = text
    finally:
        vlm_working.discard(session_id)


async def ask_vlm(photo, question: str, language: str, started: float, objects=None,
                  session_id: str = None, sound: bytes = None):
    """-> a short answer from what the camera saw, "Let me look closer…" (the answer will come
    with the next description), or None (not ready, busy).
    YOLO's findings are given to the model as hints, so both agree.
    Step 6.20d: Arabic / French -> Whisper translates the spoken question (sound) to English."""
    problem = vlm_problem(language)
    if not problem and language != "en":
        if sound is None:
            problem = "no recording to translate"
        else:
            english = await run_in_threadpool(listener.translate_to_english, io.BytesIO(sound), language)
            print(f"VLM  \"{question}\" [{language}] = \"{english}\"")
            question = english
            if not question:
                problem = "the question could not be translated"
    if problem:
        print(f"VLM  \"{question}\" skipped: {problem}")
        return None
    if objects is None:
        objects = await run_in_threadpool(detector.detect, photo)
    elapsed = time.perf_counter() - started
    if elapsed <= VLM_INLINE_UNTIL:
        return await _vlm_text(photo, question, language, objects, wait=0.5)
    if session_id is None or session_id in vlm_working:
        print(f"VLM  \"{question}\" skipped: too late ({elapsed:.1f} s) for an answer now")
        return None
    print(f"VLM  \"{question}\" at {elapsed:.1f} s: answered with the next description")
    vlm_working.add(session_id)
    vlm_answer_of_session.pop(session_id, None)
    task = asyncio.create_task(_vlm_in_background(session_id, photo, question, language, objects))
    background_tasks.add(task)
    task.add_done_callback(background_tasks.discard)
    return translator.to_language(LOOKING, language)


async def past_answer(session_id: str, question: str, language: str, started: float) -> str:
    """Step 6.18 + 6.19b, the doctor's pipeline: the question -> the relevant STORED frame ->
    the VLM looks at that frame to answer ("what color was the couch I passed?")."""
    frame = await run_in_threadpool(memory.recall, session_id, question)
    text = await run_in_threadpool(memory.answer_about_the_past, session_id, question, language, frame)
    if (frame and frame.get("has_picture") and not frame.get("read") and not vlm_problem(language)
            and language == "en"          # Arabic/French: the memory's own answer (no extra wait)
            and time.perf_counter() - started <= VLM_INLINE_UNTIL):
        jpeg = memory.picture(frame["id"])
        if jpeg:
            detail = await _vlm_text(Image.open(io.BytesIO(jpeg)), question, language,
                                     frame.get("objects") or [], wait=0.5)
            if detail and detail != vlm.UNSURE:
                text += " " + detail
    return text


PAGE_WAIT = 7.5   # step 6.18c: the phone waits 10 s for an answer; keep a margin for the network


def page_ready_text(session_id: str, language: str) -> str:
    """The paper that was just read, said once: its text, or "I can't read anything"."""
    page_not_said_yet.discard(session_id)
    page = last_page_of_session.get(session_id)
    return asker.TEXT_SAYS[language].format(page) if page else asker.NOTHING_TO_READ[language]


async def read_page_now(session_id: str, photo, language: str, started: float) -> str:
    """Step 6.18c: "read this paper". Before, /ask always answered "Reading the paper…" and
    the text came with a later description, which stayed silent when the scene had not
    changed. Now /ask WAITS for the reading (up to PAGE_WAIT s since the request started) and
    says the text itself. Only a very slow reading still goes to the next description."""
    if session_id not in reading_page:
        start_reading_page(session_id, photo)
    while session_id in reading_page and time.perf_counter() - started < PAGE_WAIT:
        await asyncio.sleep(0.2)
    if session_id not in reading_page and session_id in page_not_said_yet:
        return page_ready_text(session_id, language)
    return READING_PAGE[language]


def start_reading(session_id: str, photo, signs: list):
    reading_now.add(session_id)
    task = asyncio.create_task(read_in_background(session_id, photo, signs))
    background_tasks.add(task)
    task.add_done_callback(background_tasks.discard)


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

    # 0) Is the photo usable at all? The user cannot see a finger on the lens (step 4.11).
    #    Step 6.16: a dim, flat or slightly blurry photo is improved first, and a dark one
    #    is rescued when it can be. `improved` says what was done.
    photo, problem, improved = await run_in_threadpool(enhance.usable, photo)
    if problem:
        last_scene_of_session[session_id] = []
        total_ms = elapsed_ms(start)
        print(f"/describe ({trigger})  photo: {problem} · total {total_ms} ms")  # not improvable
        return {"text": quality.ADVICE[problem][language], "photo_problem": problem,
                "scene_changed": True, "alert": None, "objects": [],
                "faces": await run_in_threadpool(face_finder.find_faces, photo),   # step 6.15
                "timing_ms": {"yolo": 0, "depth": 0, "total": total_ms}}

    # 1) YOLO: what + where
    yolo_start = time.perf_counter()
    objects = await run_in_threadpool(detector.detect, photo)
    found_now = len(objects)
    objects = steady(session_id, objects)           # step 7.3: keep a steady answer
    yolo_ms = elapsed_ms(yolo_start)

    # 1a) Step 7.5: while walking, a blurred floor was reported as "a person, 50 cm". On a shaky
    #     photo, keep only what YOLO is really sure about.
    shaky = await run_in_threadpool(quality.looks_blurry, photo)
    if shaky or "rescued from dark" in improved:     # step 6.16: a rescued photo is noisy too
        objects = [o for o in objects if o.get("confidence", 1) >= SURE_WHEN_BLURRY]

    # 1b) Nothing found: say "hold the phone still" only if the photo really is blurry (4.11).
    if not objects and shaky:
        last_scene_of_session[session_id] = []
        total_ms = elapsed_ms(start)
        print(f"/describe ({trigger})  yolo {yolo_ms} ms · photo: blurry · total {total_ms} ms")
        return {"text": quality.ADVICE["blurry"][language], "photo_problem": "blurry",
                "scene_changed": True, "alert": None, "objects": [],
                "faces": await run_in_threadpool(face_finder.find_faces, photo),   # step 6.15
                "timing_ms": {"yolo": yolo_ms, "depth": 0, "total": total_ms}}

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
    light.add_colours(photo, objects)      # step 4.12: is the traffic light red or green?
    front = depth.closest_in_front(dmap)

    # 3) Signs, in the background: never makes /describe wait.
    signs = [o for o in objects if o["name"] == "sign"]
    before = last_scene_of_session.get(session_id) or []
    sign_is_new = not any(name == "sign" for name, _ in before)
    extra = ""
    sign_mode = "-"
    if signs:
        old = known_sign(session_id, signs)
        if old:
            for o in signs:
                o["text"] = old
        if old and (session_id in not_said_yet or trigger == "tap"):
            extra = SIGN_SAYS[language].format(old)        # read in the background: say it now, once
            not_said_yet.discard(session_id)
            sign_mode = "said"
        elif (sign_is_new or trigger == "tap" or not old) and session_id not in reading_now:
            start_reading(session_id, photo, signs)       # read it while we answer
            extra = READING[language]
            sign_mode = "reading started"
        elif session_id in reading_now:
            sign_mode = "still reading"

    signature = scene_signature(objects)
    scene_changed = before != signature
    last_scene_of_session[session_id] = signature

    text = detector.build_text(objects, language)
    must_say = False
    if session_id in page_not_said_yet and session_id not in reading_page:   # 4.13: say it once
        text += " " + page_ready_text(session_id, language)
        must_say = True
    if session_id in vlm_answer_of_session:          # step 6.19c: the VLM answer that came late
        text += " " + vlm_answer_of_session.pop(session_id)
        must_say = True
    for o in objects:                      # step 4.12: say the colour of the light
        if o["name"] == "traffic light" and o.get("color"):
            text += " " + light.says(o["color"], language)
            break
    if extra:
        text += " " + extra
        must_say = must_say or sign_mode == "said"

    # Step 7.5: the same sentence six times in a row is noise. If nothing changed in the
    # words, tell the app so it can stay quiet.
    if text == last_text_of_session.get(session_id):
        scene_changed = False
    # Step 6.18c: a paper or sign that was just read is ALWAYS said, even if the objects
    # did not change (the phone only speaks when scene_changed is true).
    if must_say:
        scene_changed = True
    last_text_of_session[session_id] = text

    # Step 6.15 (privacy): where the faces are, so the phone blurs them before saving any picture.
    faces_start = time.perf_counter()
    faces_found = await run_in_threadpool(face_finder.find_faces, photo)
    faces_ms = elapsed_ms(faces_start)

    # Step 6.18: the multimedia database keeps only USEFUL frames: sharp (not shaky), new (the
    # scene changed) and informative (something was found). In the background: no waiting.
    if scene_changed and objects and not shaky and "rescued from dark" not in improved:
        asyncio.get_running_loop().run_in_executor(
            None, memory.remember, session_id, photo, text, [dict(o) for o in objects], faces_found)

    total_ms = elapsed_ms(start)
    remembered = len(objects) - found_now
    print(f"/describe ({trigger})  yolo {yolo_ms} ms ({found_now} found"
          f"{f', {remembered} remembered' if remembered else ''}) · "
          f"depth {depth_ms} ms ({depth_mode}) · sign: {sign_mode} · "
          f"faces {len(faces_found) if faces_found is not None else 'not checked'} ({faces_ms} ms) · "
          f"improved: {', '.join(improved) or '-'} · "
          f"total {total_ms} ms")

    return {
        "text": text,
        "photo_problem": None,             # the photo was fine (step 4.11)
        "scene_changed": scene_changed,
        "alert": detector.build_alert(objects, language, front),
        "objects": objects,
        "faces": faces_found,              # step 6.15: [[l, t, r, b]] fractions, None = not checked
        "improved": improved,              # step 6.16: what was done to the photo ([] = nothing)
        "timing_ms": {"yolo": yolo_ms, "depth": depth_ms, "faces": faces_ms, "total": total_ms},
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

    # 0) A dark or covered camera: answer before spending 3 seconds on Whisper (step 4.11).
    #    Step 6.16: improved / rescued first when possible.
    photo, problem, _ = await run_in_threadpool(enhance.usable, photo)
    if problem:
        total_ms = elapsed_ms(start)
        print(f"/ask  photo: {problem} · total {total_ms} ms")
        return {"question": "", "text": quality.ADVICE[problem][language], "understood": False,
                "reason": "bad_photo", "timing_ms": {"whisper": 0, "total": total_ms}}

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

    # Step 6.18: "What was written on the door I just passed?" -> the stored frames.
    if memory.about_the_past(question):
        text = await past_answer(session_id, question, language, start)       # step 6.19b
        total_ms = elapsed_ms(start)
        print(f"/ask  \"{question}\" -> memory · whisper {whisper_ms} ms · total {total_ms} ms")
        return {"question": question, "text": text, "understood": True, "reason": None,
                "timing_ms": {"whisper": whisper_ms, "total": total_ms}}

    intent, wanted = asker.understand(question)
    # Step 4.16: "and how far?" has no object in it, so use the one asked about before.
    if wanted:
        last_asked_of_session[session_id] = wanted
    elif intent in ("where", "far"):
        wanted = last_asked_of_session.get(session_id)
    # Step 6.19b: a detail ("what color is it?") or a question the rules don't know -> the VLM.
    if (intent is None or (vlm.wants_details(question) and intent not in ("read", "sign", "safe"))):
        text = await ask_vlm(photo, question, language, start, session_id=session_id, sound=sound)
        if text:
            total_ms = elapsed_ms(start)
            print(f"/ask  \"{question}\" -> vlm · whisper {whisper_ms} ms · total {total_ms} ms")
            return {"question": question, "text": text, "understood": True, "reason": None,
                    "timing_ms": {"whisper": whisper_ms, "total": total_ms}}
    if intent is None:
        return {"question": question, "text": asker.NOT_UNDERSTOOD[language], "understood": False,
                "reason": "not_understood", "timing_ms": {"whisper": whisper_ms, "total": elapsed_ms(start)}}

    # Step 4.13: "read this paper". No YOLO, no depth: just read the whole photo,
    # which also keeps the answer under the 8 second limit of the contract.
    if intent == "read":
        text = await read_page_now(session_id, photo, language, start)
        total_ms = elapsed_ms(start)
        print(f"/ask  \"{question}\" -> read · whisper {whisper_ms} ms · "
              f"{'still reading, said later' if text == READING_PAGE[language] else 'read'} · total {total_ms} ms")
        return {"question": question, "text": text, "understood": True,
                "reason": None, "timing_ms": {"whisper": whisper_ms, "total": total_ms}}

    # 2) The same AI as /describe: what, where, how far (and the sign only if asked)
    vision_start = time.perf_counter()
    objects = await run_in_threadpool(detector.detect, photo)
    dmap = await run_in_threadpool(depth.depth_map, photo)
    depth.add_distances(objects, dmap)
    detector.update_hazards(objects)
    light.add_colours(photo, objects)      # step 4.12
    alert = detector.build_alert(objects, language, depth.closest_in_front(dmap))
    sign_text = None
    remembered = None          # 4.8: (text, seconds ago) when the sign is not in the photo any more
    sign_mode = "-"
    if intent == "sign":
        signs = [o for o in objects if o["name"] == "sign"]
        if signs:
            sign_text = known_sign(session_id, signs)      # /describe already read this sign?
            sign_mode = "remembered"
            if not sign_text:
                sign_text = await read_and_remember(session_id, photo, signs)
                sign_mode = "read"
            not_said_yet.discard(session_id)               # said now: don't say it again in /describe
        else:
            remembered = last_sign(session_id)             # no sign now: the last one we read
            sign_mode = "from memory" if remembered else "none"
    vision_ms = elapsed_ms(vision_start)

    # 3) The answer
    text = asker.answer(intent, wanted, objects, alert, sign_text, language, remembered)
    total_ms = elapsed_ms(start)
    print(f"/ask  \"{question}\" -> {intent} {wanted or ''} · whisper {whisper_ms} ms · "
          f"vision {vision_ms} ms (sign {sign_mode}) · total {total_ms} ms")

    return {
        "question": question,
        "text": text,
        "understood": True,
        "reason": None,
        "timing_ms": {"whisper": whisper_ms, "vision": vision_ms, "total": total_ms},
    }


# =====================================================================
# Step 6.14: voice control. The user talks to the app without any button.
# =====================================================================

ARABIC_LETTERS = set("ابتثجحخدذرزسشصضطظعغفقكلمنهويءآأإةى")


def looks_arabic(text: str) -> bool:
    return sum(ch in ARABIC_LETTERS for ch in text) >= 2


async def answer_question(photo, question: str, intent: str, wanted, language: str, session_id: str,
                          started: float = None):
    """The same answer as /ask (steps 2 and 3 of /ask), for a question heard by /command."""
    if intent == "read":
        return await read_page_now(session_id, photo, language, started or time.perf_counter())
    objects = await run_in_threadpool(detector.detect, photo)
    dmap = await run_in_threadpool(depth.depth_map, photo)
    depth.add_distances(objects, dmap)
    detector.update_hazards(objects)
    light.add_colours(photo, objects)
    alert = detector.build_alert(objects, language, depth.closest_in_front(dmap))
    sign_text = None
    remembered = None
    if intent == "sign":
        signs = [o for o in objects if o["name"] == "sign"]
        if signs:
            sign_text = known_sign(session_id, signs) or await read_and_remember(session_id, photo, signs)
            not_said_yet.discard(session_id)
        else:
            remembered = last_sign(session_id)
    return asker.answer(intent, wanted, objects, alert, sign_text, language, remembered)


@app.post("/command")
async def command(
    audio: UploadFile = File(...),
    language: str = Form(...),               # the app's language now
    session_id: str = Form(...),
    screen: str = Form("live"),              # "start" | "live" | "settings"
    image: Optional[UploadFile] = File(None),  # the photo at that moment (live screen only)
):
    """What did the user say to the app?

    Answer: {heard, language, language_changed, intent, value, text, timing_ms}
      intent: start_camera | stop_camera | repeat | open_settings | close_settings |
              set_language (value en/ar/fr) | faster | slower | help | question | none
      language: the language the user spoke (the app switches to it when language_changed)
      text: the answer to a question (with the photo), else ""
    """
    start = time.perf_counter()
    check_language(language)
    sound = await audio.read()
    if not sound:
        raise error(400, "bad_audio", "The recording is empty.")

    # 1) Whisper, letting it guess the language (Arabic? English? French?)
    whisper_start = time.perf_counter()
    try:
        heard, spoken, sure = await run_in_threadpool(listener.transcribe_detect, io.BytesIO(sound))
        if looks_arabic(heard):
            spoken = "ar"
        elif spoken == "ar":
            # Step 6.21: Whisper said "Arabic" but wrote English letters ("what is in front of
            # me"): it was English (or French) with an accent, not Arabic. Without this, the app
            # switched to Arabic for an English question.
            spoken = language if language != "ar" else "en"
        understood = bool(commands.understand_command(heard)[0] or asker.understand(heard)[0]
                          or (spoken == "en" and vlm.looks_like_question(heard)))
        # Step 6.19d: English with a Lebanese accent was sometimes taken for Arabic, SURE of it,
        # and written as Arabic nonsense ("is there a bag" -> "زولقار في دور"). Now ANY other
        # language that gives nothing understood is listened to once more in the app's language.
        if spoken not in LANGUAGES or (spoken != language and not understood):
            # Not sure and not understood: listen ONCE more, with the app's language as a hint.
            # (Most of the time the first listening is enough: Whisper runs only once.)
            spoken = language
            heard, _ = await run_in_threadpool(listener.transcribe, io.BytesIO(sound), language)
    except Exception:
        raise error(400, "bad_audio", "This recording could not be read.")
    whisper_ms = elapsed_ms(whisper_start)

    def reply(intent, value=None, text="", lang=None):
        lang = lang or spoken
        total_ms = elapsed_ms(start)
        print(f"/command ({screen})  \"{heard}\" [{lang}] -> {intent} {value or ''} · "
              f"whisper {whisper_ms} ms · total {total_ms} ms")
        return {
            "heard": heard,
            "language": lang,
            "language_changed": intent != "none" and lang != language,
            "intent": intent,
            "value": value,
            "text": text,
            "timing_ms": {"whisper": whisper_ms, "total": total_ms},
        }

    if len(heard.strip()) < 2:
        return reply("none", lang=language)

    # 2) A command? ("repeat", "speak Arabic", "faster", "settings"...)
    intent, value = commands.understand_command(heard)
    if intent == "set_language":
        return reply("set_language", value, lang=value)   # answer in the language asked for
    if intent:
        return reply(intent)

    # 2b) About the past? ("what was written on the door I just passed?") -> memory (step 6.18)
    if memory.about_the_past(heard):
        return reply("question", text=await past_answer(session_id, heard, spoken, start))

    # 3) A question? ("where is the door?") -> answered with the photo, like /ask
    q_intent, wanted = asker.understand(heard)
    # Step 6.19b: a detail, or a clear question the rules don't know -> the VLM (with the photo).
    details = vlm.wants_details(heard) and q_intent not in ("read", "sign", "safe")
    if (details or (q_intent is None and vlm.looks_like_question(heard))) and image is not None \
            and not vlm_problem(spoken):
        photo = open_photo(await image.read())
        photo, problem, _ = await run_in_threadpool(enhance.usable, photo)
        if problem:
            return reply("question", text=quality.ADVICE[problem][spoken])
        text = await ask_vlm(photo, heard, spoken, start, session_id=session_id, sound=sound)
        if text:
            return reply("question", text=text)
        if q_intent is None:
            return reply("none", lang=language)
        await image.seek(0)                                # the rules below read the photo again
    if q_intent is None:
        if vlm.looks_like_question(heard):
            print(f"/command  \"{heard}\" [{spoken}]: a question the rules don't know"
                  f"{'' if image is not None else ' (no photo)'}; VLM: {vlm_problem(spoken) or 'not used'}")
        return reply("none", lang=language)                # people talking nearby: ignore
    if wanted:
        last_asked_of_session[session_id] = wanted
    elif q_intent in ("where", "far"):
        wanted = last_asked_of_session.get(session_id)
    if image is None:
        return reply("question")                           # no photo (start screen): the app opens the camera
    photo = open_photo(await image.read())
    photo, problem, _ = await run_in_threadpool(enhance.usable, photo)   # step 6.16
    if problem:
        return reply("question", text=quality.ADVICE[problem][spoken])
    text = await answer_question(photo, heard, q_intent, wanted, spoken, session_id, start)
    return reply("question", text=text)


# =====================================================================
# Step 6.18: the memory (multimedia database): search by time or by meaning.
# Opened from the web dashboard (menu "Search frames").
# =====================================================================
# =====================================================================
# Step 6.20: live video with WebRTC. The phone streams its camera to the server; the live
# page (opened from the dashboard, menu "Live video") watches it with the faces blurred.
# =====================================================================
@app.on_event("shutdown")
async def close_streams():
    if stream is not None:
        await stream.close_all()


def _need_stream():
    if stream is None:
        raise error(503, "no_streaming",
                    f"Live video needs aiortc: python -m pip install aiortc ({_STREAM_MISSING})")


async def _offer(request: Request) -> dict:
    try:
        body = await request.json()
        sdp, kind = body["sdp"], body["type"]
    except Exception:
        raise error(400, "bad_offer", "Send JSON with sdp and type.")
    if kind != "offer" or "m=video" not in sdp:
        raise error(400, "bad_offer", "This is not a video offer.")
    return body


@app.post("/stream/phone")
async def stream_phone(request: Request):
    """The phone starts streaming: {session_id, sdp, type} -> the server's answer {sdp, type}."""
    _need_stream()
    body = await _offer(request)
    session_id = str(body.get("session_id") or "").strip()
    if not session_id:
        raise error(400, "no_session", "session_id is missing.")
    return await stream.phone_offer(session_id, body["sdp"], body["type"])


@app.post("/stream/view")
async def stream_view(request: Request):
    """A live page wants to watch: {session, sdp, type} -> the server's answer {sdp, type}."""
    _need_stream()
    body = await _offer(request)
    try:
        return await stream.viewer_offer(str(body.get("session") or ""), body["sdp"], body["type"])
    except KeyError:
        raise error(404, "not_streaming", "This phone is not streaming now.")


@app.get("/stream/sessions")
def stream_sessions():
    return stream.sessions() if stream is not None else []


@app.get("/live", response_class=HTMLResponse)
def live_page():
    return stream_page.LIVE


@app.get("/live/send", response_class=HTMLResponse)
def live_send_page():
    return stream_page.SEND


@app.get("/memory", response_class=HTMLResponse)
def memory_home():
    return memory_page.HTML


@app.get("/memory/status")
def memory_status():
    return memory.status()


@app.get("/memory/sessions")
def memory_sessions():
    return memory.sessions()


@app.post("/debug/log")
async def phone_log(request: Request):
    """Step 6.23: the app's own messages, printed here (voice control, live video...)."""
    try:
        lines = (await request.json()).get("lines") or []
    except Exception:
        lines = []
    for line in lines[:300]:
        print(f"PHONE {str(line)[:300]}")
    return {"ok": True}


@app.get("/vlm/status")
def vlm_status():
    return {**vlm.status(), "translator": translator.status()}


@app.get("/memory/search")
async def memory_search(q: str = "", session: str = "", minutes: float = 0, limit: int = 24):
    start = time.perf_counter()
    found = await run_in_threadpool(memory.search, q, session or None, minutes or None, min(limit, 100))
    total_ms = elapsed_ms(start)
    print(f"/memory/search  \"{q}\" -> {len(found)} frames · {memory.status()['search']} · {total_ms} ms")
    return {"query": q, "results": found, "search": memory.status()["search"], "ms": total_ms}


@app.get("/memory/frame/{frame_id}.jpg")
def memory_frame(frame_id: int):
    jpeg = memory.picture(frame_id)
    if jpeg is None:
        raise error(404, "no_picture", "This frame has no picture.")
    return Response(content=jpeg, media_type="image/jpeg")


@app.post("/memory/forget")
def memory_forget(session: str = Form("")):
    return {"deleted": memory.forget(session or None)}
