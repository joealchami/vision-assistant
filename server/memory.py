"""Step 6.18: the multimedia database of the server (the doctor's PDF):
"keeps only useful frames: sharp, new and informative", "stores frames with text, objects
and time, and finds them by time or by meaning", and the assistant "finds the most
relevant stored frames" ("What was written on the door I just passed?").

One SQLite file, memory.db, next to this file (in .gitignore). One row per useful frame:
    session, time, sentence said, text read (signs, papers), objects (json),
    meaning vector (multilingual model), small picture (480 px, FACES BLURRED, step 6.15)
Kept 7 days, then deleted. Search:
    by time      newest first, or the last N minutes of a session
    by meaning   a multilingual sentence model: "exit" also finds "sortie" and "مخرج".
                 If the model is not installed, a word search is used instead.

Test alone:  python memory.py
"""
import io
import json
import os
import re
import sqlite3
import threading
import time

import numpy as np
from PIL import Image

import quality

HERE = os.path.dirname(os.path.abspath(__file__))
DB_FILE = os.path.join(HERE, "memory.db")
KEEP_DAYS = 7
MIN_GAP = 3.0          # seconds between two stored frames of the same session (unless new text)
SHARP_ENOUGH = 0.09    # step 6.18b: kept frames must be sharp (quality.softness, 0 = sharp; 0.12 = blurry)
GOOD_MATCH = 0.25      # step 6.18b: a search result must mean at least this close to the query ...
CLOSE_TO_BEST = 0.80   # ... and be close to the best one, so "chair" no longer lists every frame
MODEL_NAME = os.getenv("MEMORY_MODEL", "sentence-transformers/paraphrase-multilingual-MiniLM-L12-v2")

_lock = threading.Lock()
_model = None
_model_state = "not loaded"        # "loading", "ready", or why it is not available
_last_stored: dict[str, float] = {}
_last_look: dict = {}          # step 6.21: session -> (picture fingerprint, object names, time)
SAME_LOOK = 0.12               # under 12% different pixels (16x16 fingerprint) = the same picture
SAME_LOOK_FOR = 60.0           # s: after a minute, the same place is stored again (time search)
_last_cleanup = 0.0


# ------------------------------------------------------------------ database
def _db():
    con = sqlite3.connect(DB_FILE, check_same_thread=False)
    con.execute("""CREATE TABLE IF NOT EXISTS frames (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        session TEXT NOT NULL,
        at REAL NOT NULL,
        said TEXT,
        read TEXT,
        objects TEXT,
        vector BLOB,
        jpeg BLOB,
        width INTEGER,
        height INTEGER)""")
    con.execute("CREATE INDEX IF NOT EXISTS frames_session_at ON frames (session, at)")
    con.execute("CREATE INDEX IF NOT EXISTS frames_at ON frames (at)")
    return con


_con = _db()


# ------------------------------------------------------------------ meaning model
def load_model():
    """Loads the multilingual sentence model once (in the background at startup)."""
    global _model, _model_state
    if _model is not None or _model_state == "loading":
        return
    _model_state = "loading"
    try:
        from sentence_transformers import SentenceTransformer
        _model = SentenceTransformer(MODEL_NAME, device="cpu")
        _model.encode(["warm up"])
        _model_state = "ready"
        print(f"Memory: meaning search ready ({MODEL_NAME.split('/')[-1]})")
    except Exception as e:
        _model = None
        _model_state = f"word search only ({e.__class__.__name__}: {e})"[:200]
        print(f"Memory: {_model_state}")


def _vector(text: str):
    if _model is None or not text.strip():
        return None
    return np.asarray(_model.encode([text], normalize_embeddings=True)[0], dtype=np.float32)


def status():
    count = _con.execute("SELECT COUNT(*) FROM frames").fetchone()[0]
    return {"frames": count, "search": "meaning" if _model is not None else "words", "model": _model_state}


# ------------------------------------------------------------------ privacy
def _blur(photo, faces, objects):
    """Pixelate the faces (from faces.py) and the head of every person, like the phone does."""
    image = photo.convert("RGB").copy()
    w, h = image.size
    areas = list(faces or [])
    for o in objects:
        b = o.get("box")
        if o.get("name") == "person" and b and len(b) == 4:
            areas.append([b[0], b[1], b[2], b[1] + (b[3] - b[1]) * 0.30])
    for l, t, r, bt in areas:
        pad_x, pad_y = (r - l) * 0.25, (bt - t) * 0.25
        x0, y0 = int(max(0, (l - pad_x) * w)), int(max(0, (t - pad_y) * h))
        x1, y1 = int(min(w, (r + pad_x) * w)), int(min(h, (bt + pad_y) * h))
        if x1 - x0 < 2 or y1 - y0 < 2:
            continue
        part = image.crop((x0, y0, x1, y1))
        blocks = max(1, (x1 - x0) // max(4, (x1 - x0) // 6))
        small = part.resize((blocks, max(1, blocks * (y1 - y0) // (x1 - x0))), Image.BILINEAR)
        image.paste(small.resize(part.size, Image.NEAREST), (x0, y0))
    return image


def _thumbnail(photo):
    image = photo.copy()
    image.thumbnail((480, 480))
    out = io.BytesIO()
    image.save(out, format="JPEG", quality=70)
    return out.getvalue(), image.size


# ------------------------------------------------------------------ storing
def _fingerprint(photo):
    """16x16 grey picture -> which pixels are brighter than the average (256 yes/no)."""
    small = np.asarray(photo.convert("L").resize((16, 16)), dtype=np.float32)
    return small > small.mean()


def _same_as_last(session: str, look, names, now: float) -> bool:
    """Step 6.21: the doctor asks to keep only NEW frames. Standing still in front of a door
    stored the same door every few seconds; now an almost identical picture with the same
    objects, less than a minute after the last kept one, is skipped."""
    last = _last_look.get(session)
    if last is None:
        return False
    last_look, last_names, at = last
    return (now - at < SAME_LOOK_FOR and set(names) == last_names
            and float(np.mean(look != last_look)) < SAME_LOOK)


def remember(session: str, photo, said: str, objects: list, faces, read: str = ""):
    """Store one useful frame. faces = None means they were not checked: then the
    frame is stored WITHOUT its picture (never an unblurred face)."""
    now = time.time()
    if not read and now - _last_stored.get(session, 0) < MIN_GAP:
        return None
    if not read and quality.softness(photo) > SHARP_ENOUGH:   # step 6.18b: a soft photo is not useful
        return None
    names = [o.get("name", "") for o in objects]
    look = _fingerprint(photo)
    if not read and _same_as_last(session, look, names, now):   # step 6.21: not new
        return None
    _last_stored[session] = now
    _last_look[session] = (look, set(names), now)
    clean = [{k: o.get(k) for k in ("name", "position", "distance_m", "hazard", "box", "text")}
             for o in objects]
    jpeg, size = (None, (0, 0))
    if faces is not None:
        jpeg, size = _thumbnail(_blur(photo, faces, objects))
    vector = _vector(f"{said} {read} {' '.join(names)}")
    with _lock:
        cur = _con.execute(
            "INSERT INTO frames (session, at, said, read, objects, vector, jpeg, width, height) "
            "VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)",
            (session, now, said, read, json.dumps(clean, ensure_ascii=False),
             vector.tobytes() if vector is not None else None, jpeg, size[0], size[1]))
        _con.commit()
    _cleanup_sometimes()
    return cur.lastrowid


ATTACH_WITHIN = 6.0    # step 6.18b: a sign read within 6 s of the last frame belongs to it


def remember_text(session: str, photo, read: str, faces, objects=None, said: str = "", attach: bool = True):
    """Step 6.18b: text was read (a sign, or a paper on request). Before, it was only added to the
    session's latest frame, so it was LOST when there was none (a paper held close: no objects,
    so no frame). Now: a sign is added to a frame of the last few seconds, otherwise (and always
    for a paper) the photo that was read is kept as its own frame, with its text."""
    if not read:
        return None
    if attach:
        with _lock:
            row = _con.execute("SELECT id, at FROM frames WHERE session = ? ORDER BY at DESC LIMIT 1",
                               (session,)).fetchone()
        if row and time.time() - row[1] <= ATTACH_WITHIN:
            add_text(session, read)
            return row[0]
    return remember(session, photo, said, objects or [], faces, read=read)


def add_text(session: str, read: str):
    """A sign or a paper was read (OCR, in the background): add it to the session's
    latest frame, and recompute its meaning vector."""
    if not read:
        return
    with _lock:
        row = _con.execute("SELECT id, said, read, objects FROM frames WHERE session = ? "
                           "ORDER BY at DESC LIMIT 1", (session,)).fetchone()
        if not row:
            return
        frame_id, said, old, objects = row
        if read in (old or ""):
            return
        both = f"{old} · {read}" if old else read
        names = " ".join(o.get("name", "") for o in json.loads(objects or "[]"))
    vector = _vector(f"{said} {both} {names}")
    with _lock:
        _con.execute("UPDATE frames SET read = ?, vector = ? WHERE id = ?",
                     (both, vector.tobytes() if vector is not None else None, frame_id))
        _con.commit()


def _cleanup_sometimes():
    """Keep only 7 days (the PDF: "delete old frames")."""
    global _last_cleanup
    now = time.time()
    if now - _last_cleanup < 3600:
        return
    _last_cleanup = now
    with _lock:
        gone = _con.execute("DELETE FROM frames WHERE at < ?", (now - KEEP_DAYS * 86400,)).rowcount
        _con.commit()
    if gone:
        print(f"Memory: {gone} frames older than {KEEP_DAYS} days deleted")


def forget(session: str = None):
    """Delete one session's frames, or everything."""
    with _lock:
        if session:
            n = _con.execute("DELETE FROM frames WHERE session = ?", (session,)).rowcount
        else:
            n = _con.execute("DELETE FROM frames").rowcount
        _con.commit()
    return n


# ------------------------------------------------------------------ finding
_WORD = re.compile(r"\w+", re.UNICODE)


def _words(text: str) -> set:
    t = (text or "").lower()
    t = re.sub(r"[ً-ْ]", "", t).replace("ة", "ه").replace("أ", "ا").replace("إ", "ا").replace("آ", "ا")
    return {w for w in _WORD.findall(t) if len(w) > 1}


def search(query: str = "", session: str = None, minutes: float = None, limit: int = 24):
    """By meaning (or words), optionally inside one session and the last N minutes.
    An empty query = by time, newest first. -> list of dicts, best first."""
    sql = "SELECT id, session, at, said, read, objects, vector, jpeg IS NOT NULL, width, height FROM frames"
    where, args = [], []
    if session:
        where.append("session = ?")
        args.append(session)
    if minutes:
        where.append("at >= ?")
        args.append(time.time() - minutes * 60)
    if where:
        sql += " WHERE " + " AND ".join(where)
    sql += " ORDER BY at DESC LIMIT 5000"
    with _lock:
        rows = _con.execute(sql, args).fetchall()

    def as_dict(r, score=None):
        return {"id": r[0], "session": r[1], "at": r[2], "said": r[3] or "", "read": r[4] or "",
                "objects": json.loads(r[5] or "[]"), "has_picture": bool(r[7]),
                "width": r[8], "height": r[9], "score": None if score is None else round(float(score), 3)}

    query = (query or "").strip()
    if not query:
        return [as_dict(r) for r in rows[:limit]]

    asked = _vector(query)
    asked_words = _words(query)
    scored = []
    for r in rows:
        text_words = _words(f"{r[3]} {r[4]} " + " ".join(o.get("name", "") for o in json.loads(r[5] or "[]")))
        overlap = len(asked_words & text_words) / max(1, len(asked_words))
        if asked is not None and r[6]:
            score = float(np.dot(asked, np.frombuffer(r[6], dtype=np.float32))) + 0.15 * overlap
        else:
            score = overlap
        if score > 0:
            scored.append((score, r))
    scored.sort(key=lambda s: s[0], reverse=True)
    if asked is not None and scored:                 # step 6.18b: only the frames that really match
        bar = max(GOOD_MATCH, scored[0][0] * CLOSE_TO_BEST)
        scored = [(s, r) for s, r in scored if s >= bar]
    return [as_dict(r, s) for s, r in scored[:limit]]


WRITING_WORDS = ["written", "write", "say", "said", "sign", "read", "text", "label",
                 "écrit", "ecrit", "panneau", "lu ", "dit", "étiquette",
                 "مكتوب", "كتب", "يافطة", "يافطه", "لافتة", "لافته", "قريت", "قرأت", "اقرا"]


def about_writing(question: str) -> bool:
    q = f" {(question or '').lower()} "
    return any(w in q for w in WRITING_WORDS)


def recall(session: str, question: str, minutes: float = 30):
    """For a question about the past: the best frame of this session in the last N minutes.
    A question about writing ("what was written...", "شو كان مكتوب") takes the latest frame
    where something was READ, in any language. -> dict or None."""
    if about_writing(question):
        since = time.time() - minutes * 60
        with _lock:
            row = _con.execute("SELECT id FROM frames WHERE session = ? AND at >= ? AND read <> '' "
                               "AND read IS NOT NULL ORDER BY at DESC LIMIT 1", (session, since)).fetchone()
        if row:
            return next((f for f in search("", session=session, minutes=minutes, limit=500)
                         if f["id"] == row[0]), None)
    found = search(question, session=session, minutes=minutes, limit=10)
    if not found:
        return None
    best = found[0]
    if _model is not None and best["score"] is not None and best["score"] < 0.25:
        return None                       # too far in meaning: better "I don't remember"
    return best


def picture(frame_id: int):
    with _lock:
        row = _con.execute("SELECT jpeg FROM frames WHERE id = ?", (frame_id,)).fetchone()
    return row[0] if row and row[0] else None


def sessions(limit: int = 50):
    with _lock:
        rows = _con.execute("SELECT session, COUNT(*), MIN(at), MAX(at) FROM frames "
                            "GROUP BY session ORDER BY MAX(at) DESC LIMIT ?", (limit,)).fetchall()
    return [{"session": s, "frames": n, "first": a, "last": b} for s, n, a, b in rows]


# ------------------------------------------------------------------ questions about the past
PAST_WORDS = [
    # English
    "just passed", "i passed", "did i pass", "passed", "before", "earlier", "a minute ago", "ago",
    "did i see", "have i seen", "did you see", "was written", "what was", "remember", "last time",
    # French
    "tout à l'heure", "tout a l'heure", "passé", "passe devant", "avant", "j'ai vu", "as-tu vu",
    "avez-vous vu", "était écrit", "etait ecrit", "il y a une minute", "souviens",
    # Arabic (also Lebanese)
    "مرقت", "مريت", "قبل", "من شوي", "شفت", "شفنا", "كان مكتوب", "شو كان", "تذكر", "بتتذكر", "فتت",
]


def about_the_past(question: str) -> bool:
    q = f" {(question or '').lower()} "
    q = re.sub(r"[ً-ْ]", "", q).replace("أ", "ا").replace("إ", "ا")
    return any(w in q for w in PAST_WORDS)


REMEMBER_READ = {"en": "{ago}, I read: {text}.", "ar": "{ago} قريت: {text}.", "fr": "{ago}, j'ai lu : {text}."}
REMEMBER_SAW = {"en": "{ago}, I saw this: {text}", "ar": "{ago} شفت هيدا: {text}", "fr": "{ago}, j'ai vu ceci : {text}"}
DONT_REMEMBER = {"en": "I don't remember seeing that in this session. I may have missed it.",
                 "ar": "ما بتذكّر إنّي شفت هيدا بهالجلسة. يمكن ما انتبهت.",
                 "fr": "Je ne me souviens pas avoir vu cela pendant cette session. J'ai pu le manquer."}
AGO = {"en": ("Just now", "A minute ago", "{} minutes ago"),
       "ar": ("من شوي", "من دقيقة", "من {} دقايق"),
       "fr": ("À l'instant", "Il y a une minute", "Il y a {} minutes")}


def answer_about_the_past(session: str, question: str, lang: str, frame=None):
    """'What was written on the door I just passed?' -> an answer from the stored frames.
    Step 6.19b: main.py may pass the frame it already recalled (to also show it to the VLM)."""
    lang = lang if lang in DONT_REMEMBER else "en"
    frame = frame or recall(session, question)
    if not frame:
        return DONT_REMEMBER[lang]
    minutes = int((time.time() - frame["at"]) // 60)
    now, one, many = AGO[lang]
    ago = now if minutes < 1 else one if minutes == 1 else many.format(minutes)
    if frame["read"]:
        return REMEMBER_READ[lang].format(ago=ago, text=frame["read"])
    return REMEMBER_SAW[lang].format(ago=ago, text=frame["said"])


if __name__ == "__main__":
    load_model()
    print(status())
    s = "test-session"
    photo = Image.new("RGB", (640, 480), (180, 180, 180))
    remember(s, photo, "In front of you: a door, about 2 meters.", [{"name": "door", "box": [0.3, 0.1, 0.6, 0.9]}], [])
    _last_stored.clear()
    _last_look.clear()
    remember(s, photo, "On your left: a chair.", [{"name": "chair"}], [])
    add_text(s, "SORTIE")
    for q in ["exit", "مخرج", "chair", "what was written on the door I just passed"]:
        found = search(q, session=s)
        print(f"{q!r:45} -> {[(f['said'][:25], f['read'], f['score']) for f in found[:2]]}")
    print("past?", about_the_past("What was written on the door I just passed?"), about_the_past("where is the door"))
    print(answer_about_the_past(s, "what was written on the door I just passed?", "en"))
    print("deleted", forget(s))
