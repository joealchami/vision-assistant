"""Vision Assistant - run every test at once (steps 4.3 to 4.14).

    1) start the server:  python -m uvicorn main:app --host 0.0.0.0 --port 8000
    2) in a SECOND terminal (same .venv, same folder):  python run_tests.py

It writes everything it finds to test_results.txt next to this file.
The test photos and recordings are read from the Desktop.
"""

import json
import pathlib
import sys
import time
import urllib.error
import urllib.request
import uuid

SERVER = "http://localhost:8000"
RUN = str(int(time.time()))[-5:]   # a new session id every run, so nothing is remembered
                                   # from the last run (the server keeps signs per session)
DESK = pathlib.Path.home() / "Desktop" / "images multi"
LINES = []
PASSED = FAILED = SKIPPED = 0


def say(line=""):
    print(line)
    LINES.append(line)


def asset(pattern):
    """Find a test file on the Desktop, whatever extension Windows added."""
    found = sorted(DESK.glob(pattern))
    return found[0] if found else None


def post(path, fields, files):
    """Send a multipart request, the same way the app does."""
    boundary = uuid.uuid4().hex
    body = b""
    for key, value in fields.items():
        body += (f"--{boundary}\r\nContent-Disposition: form-data; "
                 f'name="{key}"\r\n\r\n{value}\r\n').encode()
    for key, file in files.items():
        body += (f"--{boundary}\r\nContent-Disposition: form-data; "
                 f'name="{key}"; filename="{file.name}"\r\n'
                 f"Content-Type: application/octet-stream\r\n\r\n").encode()
        body += file.read_bytes() + b"\r\n"
    body += f"--{boundary}--\r\n".encode()
    request = urllib.request.Request(
        SERVER + path, data=body,
        headers={"Content-Type": f"multipart/form-data; boundary={boundary}"})
    try:
        with urllib.request.urlopen(request, timeout=180) as answer:
            return answer.status, json.loads(answer.read())
    except urllib.error.HTTPError as problem:
        return problem.code, json.loads(problem.read())


def check(number, title, path, files, fields, must_have=None, must_not_have=None,
          status=200, under_ms=None):
    """Run one test and say whether it passed."""
    global PASSED, FAILED, SKIPPED
    say(f"\n{number}. {title}")

    if "session_id" in fields:
        fields = {**fields, "session_id": fields["session_id"] + RUN}

    opened = {}
    for key, pattern in files.items():
        file = asset(pattern)
        if file is None:
            say(f"    SKIPPED - {pattern} is not on the Desktop")
            SKIPPED += 1
            return None
        opened[key] = file

    got_status, answer = post(path, fields, opened)
    text = answer.get("text", "") or ""
    timing = answer.get("timing_ms", {})
    total = timing.get("total")

    problems = []
    if got_status != status:
        problems.append(f"status {got_status}, expected {status}")
    wanted = must_have if isinstance(must_have, tuple) else (must_have,)   # a tuple = any of them
    if must_have and not any(w in str(answer) for w in wanted):
        problems.append(f'missing "{" or ".join(wanted)}"')
    if must_not_have and must_not_have in str(answer):
        problems.append(f'should not contain "{must_not_have}"')
    if under_ms and total and total > under_ms:
        problems.append(f"took {total} ms, over the {under_ms} ms limit")

    say(f"    answer: {text[:160] or answer}")
    if timing:
        say(f"    timing_ms: {timing}")
    if "question" in answer:
        say(f"    whisper heard: {answer['question']}")
    if problems:
        say("    FAILED - " + "; ".join(problems))
        FAILED += 1
    else:
        say("    PASSED")
        PASSED += 1
    return answer


say("=" * 70)
say("Vision Assistant - full test run")
say(time.strftime("%Y-%m-%d %H:%M"))
say("=" * 70)

# ---------------------------------------------------------------- the server
try:
    with urllib.request.urlopen(SERVER + "/health", timeout=10) as answer:
        say(f"\n1. /health\n    answer: {answer.read().decode()}\n    PASSED")
        PASSED += 1
except Exception as problem:
    say(f"\n1. /health\n    FAILED - the server is not answering ({problem})")
    say("\nStart it first:  python -m uvicorn main:app --host 0.0.0.0 --port 8000")
    pathlib.Path("test_results.txt").write_text("\n".join(LINES), encoding="utf-8")
    sys.exit(1)

# ------------------------------------------------- 4.11 is the photo usable?
check(2, "4.11 a normal photo is accepted", "/describe", {"image": "test_good.png"},
      {"language": "ar", "session_id": "t1"})

# Step 6.16: a dark photo is rescued (brightened) when it can be; only a black one is "too dark".
check(3, "4.11 + 6.16 a dark photo: rescued, or 'too dark'", "/describe", {"image": "p4_dark.png"},
      {"language": "ar", "session_id": "t2"}, must_have=("rescued from dark", "الضو خافت"))

check(4, "4.11 a covered camera", "/describe", {"image": "test_covered.png"},
      {"language": "ar", "session_id": "t3"}, must_have="يغطّي")

check(5, "4.11 a hand in part of the photo is still usable", "/describe",
      {"image": "p5_hand.png"}, {"language": "ar", "session_id": "t4"},
      must_not_have="يغطّي")

# ------------------------------------------------------ 4.3 / 4.4 what, where
check(6, "4.3 + 4.4 a real room: objects and distances", "/describe",
      {"image": "p1_good.png"}, {"language": "ar", "session_id": "t5"})

check(7, "4.3 the same photo in English", "/describe", {"image": "p1_good.png"},
      {"language": "en", "session_id": "t6"})

check(8, "4.3 the same photo in French", "/describe", {"image": "p1_good.png"},
      {"language": "fr", "session_id": "t7"})

# --------------------------------------------------------- 4.12 traffic lights
check(9, "4.12 a red light", "/describe", {"image": "real_red.png"},
      {"language": "ar", "session_id": "l1"}, must_have="أحمر")

check(10, "4.12 a yellow light", "/describe", {"image": "real_yellow.png"},
       {"language": "ar", "session_id": "l2"}, must_have="أصفر")

check(11, "4.12 a green light", "/describe", {"image": "real_green.png"},
       {"language": "ar", "session_id": "l3"}, must_have="أخضر")

# ----------------------------------------------- 4.6 signs, read in the background
check(12, "4.6 a new sign: answer at once, start reading", "/describe",
       {"image": "test3.jpg"}, {"language": "ar", "session_id": "sg", "trigger": "auto"},
       must_have="عم إقرا", under_ms=5000)

say("\n    ... waiting 10 seconds for the sign to be read ...")
time.sleep(10)

check(13, "4.6 the next photo says what the sign says", "/describe",
       {"image": "test3.jpg"}, {"language": "ar", "session_id": "sg", "trigger": "auto"},
       must_have="مكتوب على اليافطة", under_ms=5000)

check(14, "4.6 it is not repeated", "/describe", {"image": "test3.jpg"},
       {"language": "ar", "session_id": "sg", "trigger": "auto"},
       must_not_have="مكتوب على اليافطة")

check(15, "4.6 a tap says it again", "/describe", {"image": "test3.jpg"},
       {"language": "ar", "session_id": "sg", "trigger": "tap"},
       must_have="مكتوب على اليافطة")

# --------------------------------------------------------------- 4.6b /ask
check(16, "4.6b /ask about the sign (remembered, no new OCR)", "/ask",
       {"image": "test3.jpg", "audio": "q2.m4a*"},
       {"language": "ar", "session_id": "sg"}, must_have="مكتوب على اليافطة",
       under_ms=8000)

# ------------------------------------------- 4.8 the sign is gone, but remembered
check(17, "4.8 the sign is out of the photo: the server still remembers it", "/ask",
       {"image": "img5.webp", "audio": "q2.m4a*"},
       {"language": "ar", "session_id": "sg"}, must_have="آخر يافطة", under_ms=8000)

# ------------------------------------------------------- 4.13 read a paper/card
check(18, "4.13 read a card: answers at once, reads in the background", "/ask",
       {"image": "card_print.png", "audio": "q3.m4a*"},
       {"language": "ar", "session_id": "pg"}, must_have="عم إقرا الورقة",
       under_ms=8000)

say("\n    ... waiting 15 seconds for the card to be read ...")
time.sleep(15)

check(19, "4.13 the next photo says what the card says", "/describe",
       {"image": "card_print.png"}, {"language": "ar", "session_id": "pg"},
       must_have="مكتوب:", under_ms=5000)

# ------------------------------------------------------------------- errors
check(20, "error: an unknown language", "/describe", {"image": "test_good.png"},
       {"language": "xx", "session_id": "e1"}, status=400, must_have="unknown_language")

check(21, "error: the photo is not a photo", "/describe", {"image": "run_tests.py"},
       {"language": "ar", "session_id": "e2"}, status=400, must_have="bad_image")

# ----------------------------------------- 4.14 and the question understanding
say("\n22. 4.14 + question understanding (no server needed)")
try:
    import asker
    questions = [
        ("كم شخص", "people"), ("في حدا قدامي", "people"), ("how many people", "people"),
        ("combien de personnes", "people"), ("شو مكتوب", "sign"),
        ("what does the sign say", "sign"), ("اقرا الورقة", "read"),
        ("read this paper", "read"), ("lis ce papier", "read"),
        ("وين الباب", "where"), ("where is the door", "where"),
        ("فيني امشي", "safe"), ("can i walk", "safe"),
        ("شو في قدامي", "describe"), ("qu'est-ce qu'il y a devant moi", "describe"),
    ]
    wrong = []
    for question, wanted in questions:
        got, _ = asker.understand(question)
        mark = "ok " if got == wanted else "XX "
        say(f"    {mark} {question:34s} -> {got}")
        if got != wanted:
            wrong.append(question)

    person = lambda where, far: {"name": "person", "position": where, "distance_m": far}
    for people in ([], [person("center", 2.0)],
                   [person("center", 2.0), person("left", 3.0)],
                   [person("center", 2.0), person("center", 3.0), person("right", 4.0)]):
        for language in ("ar", "en", "fr"):
            say(f"    {len(people)} people [{language}]: {asker.people_answer(people, language)}")

    if wrong:
        say(f"    FAILED - not understood: {wrong}")
        FAILED += 1
    else:
        say("    PASSED")
        PASSED += 1
except Exception as problem:
    say(f"    FAILED - {problem}")
    FAILED += 1

# ------------------------------- 4.14 + 4.15 on a real photo full of people
say("\n23. 4.14 + 4.15 on a real cafe photo (people, chairs, tables)")
try:
    import asker
    photo = asset("cafe_people.png")
    if photo is None:
        say("    SKIPPED - cafe_people.png is not on the Desktop")
        SKIPPED += 1
    else:
        got, answer = post("/describe", {"language": "ar", "session_id": "cafe" + RUN},
                           {"image": photo})
        objects = answer.get("objects", [])
        say(f"    /describe: {answer.get('text', '')[:200]}")
        say(f"    timing_ms: {answer.get('timing_ms')}")
        kinds = {}
        for o in objects:
            kinds[o["name"]] = kinds.get(o["name"], 0) + 1
        say(f"    YOLO found: {kinds}")

        people = [o for o in objects if o["name"] == "person"]
        for language in ("ar", "en", "fr"):
            say(f"    4.14 [{language}]: {asker.people_answer(people, language)}")

        for name in ("person", "chair", "table"):
            here = [o for o in objects if o["name"] == name]
            if here:
                for language in ("ar", "en"):
                    say(f"    4.15 {name} [{language}]: "
                        f"{asker.answer('where', name, objects, None, None, language)}")
        say("    PASSED" if got == 200 else f"    FAILED - status {got}")
        PASSED += 1 if got == 200 else 0
        FAILED += 0 if got == 200 else 1
except Exception as problem:
    say(f"    FAILED - {problem}")
    FAILED += 1

# ------------------------------------------------------------------- the end
say("\n" + "=" * 70)
say(f"passed {PASSED}   failed {FAILED}   skipped {SKIPPED}")
say("=" * 70)
pathlib.Path("test_results.txt").write_text("\n".join(LINES), encoding="utf-8")
print("\nSaved to test_results.txt")
