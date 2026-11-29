# Firebase structure (version 1.9)

## Firestore

```
users/{uid}
    name, email, createdAt, lastSeenAt
    settings: { language, speed, receiveBy, vibration, askMode, detail, alerts, haptics,
                intervalSec, askBeforeStartingCamera, letFamilyWatch, setupDone, morseSpeed,
                serverUrl, keepPictures, recordVideo, voiceControl }
    family: [ ]     (old, not used: family access is in invites/ and access/ below)

users/{uid}/sessions/{sessionId}
    startedAt, endedAt, language, device
    live            true while the camera is open
    lastAt          updated at least every 30 s while live (heartbeat)
    lastText        the last sentence spoken (for "Watch live" on the web)
    counts: { descriptions, questions, alerts }
    hasImages       true while some events keep a replay picture (step 6.13)
    hasFrames       true while the session has a video (step 6.13b)

users/{uid}/sessions/{sessionId}/frames/{frameId}       (step 6.13b, ONLY if settings.recordVideo)
    image, width, height (480 px JPEG), time, phoneTime, text, alertLevel, alertText,
    photoProblem, objects (with box)   one per photo (about every 2 s), deleted after 7 days

users/{uid}/sessions/{sessionId}/watchers/{memberUid}   (step 6.5c)
    name, since     someone watching this session live on the web (deleted when they leave)

users/{uid}/sessions/{sessionId}/live/now                  (step 6.5d)
    image (small JPEG, 360 px), at, text, alert { level, text }, objects, language
    written by the phone after each description ONLY while someone watches;
    replaced every time, deleted when nobody watches or the session ends

users/{uid}/sessions/{sessionId}/events/{eventId}      (step 6.8, written by the phone)
    eventId         the phone's time of day, e.g. 14-20-07-123
    type: "description" | "question" | "alert"
    time            server time
    phoneTime       phone time (the order of events, also offline)
    text            the sentence that was given (spoken and/or Morse)
    question        only for type "question": what Whisper heard
    alertLevel      only for type "alert": "stop" | "careful"
    objects: [ { name, position, distance_m, hazard, box } ]   at most 10
    image, width, height, hasImage   ONLY if settings.keepPictures is on (step 6.13):
                    one 480 px JPEG (about 30 KB) for the web Replay, removed after 7 days
    serverMs        how long the AI server took (timing_ms.total)
    one event per NEW description (not the repeats), per alert, per understood question

invites/{ownerUid}_{email}            (step 6.5) the owner invites someone by email
    ownerUid, ownerName, email (small letters), createdAt

access/{ownerUid}_{memberUid}         (step 6.5) created when the invited person accepts
    ownerUid, ownerName, memberUid, memberEmail, memberName, since
```

Settings values: `language` en/ar/fr · `speed` slow/normal/fast · `receiveBy` voice/vibration/both
(`vibration` = receiveBy is not voice) · `askMode` doubleTap/holdButton/volumeButton · `detail` short/detailed ·
`intervalSec` 0 (off), 2, 3, 5 · `morseSpeed` slow/normal/fast · `serverUrl` the AI server for a real phone,
e.g. `http://192.168.1.25:8000` ('' = the emulator's `http://10.0.2.2:8000`, step 6.10) · the others are true/false.

`sessionId` is the start time, e.g. `2026-10-17_14-20-05`, so sessions sort by date naturally.
A new session starts each time the camera opens, including after the app comes back from the background.

A session counts as **live** on the web only if `live == true` **and** `lastAt` is less than 60 s old
(if the app is killed, `endedAt` is never written, but `lastAt` stops moving).

## Storage

Not used. Decision 4.10 (updated in step 6.13): **no recording is ever stored, and no image unless
the user turns on "Keep pictures for replay"** (off by default). Then each event keeps one small
picture for 7 days, deleted by the phone at the next session start. The server stores nothing.

**Faces are always blurred (step 6.15).** Every picture is prepared on the phone by
`privacy_blur.dart` before it is saved (live/now, events.image, frames): the AI server finds
the faces in every photo (`server/faces.py`, OpenCV YuNet) and sends them in /describe as
"faces"; the phone adds the head of every "person" as a backup and pixelates those areas.
If the server did not check the faces ("faces" missing or null), the picture is not saved at
all. Question answers (/ask) have no face check, so a question never keeps a picture.
So Firestore, the web Live/Replay/Video and downloaded videos never contain a clear face. The only picture is the live-watching frame above: it exists only while someone
watches, is replaced every time and is deleted when nobody watches or the session ends.

## Who writes

| Data | Written by |
| --- | --- |
| `users/{uid}` and `settings` | Mobile app, and the web dashboard's Settings page |
| `invites` | Web dashboard (the owner, Settings → Family access) |
| `access` | Web dashboard (the family member, when accepting) |
| `sessions/{sessionId}` | Mobile app |
| `events` | Mobile app (step 6.8; before: planned for the server in step 5.6) |
| Everything | Read by the web dashboard |

Security rules: `docs/firestore.rules`.
- v1 (step 5.5): a user reads and writes only their own `users/{uid}` and everything inside it.
- v2.2 (step 6.5d): family reads sessions and events; the live picture only while `letFamilyWatch` is on.
- v2.1 (step 6.5c): a family member may add themselves to `watchers` of a session, only if the owner's
  `settings.letFamilyWatch` is not false.
- v2 (step 6.5): a family member with an `access/{ownerUid}_{memberUid}` document can **read** the owner's
  profile and sessions, never write. Accepting needs an invite for the member's own **verified** email.
- Events (step 6.8): written by the phone as the owner, so rule v1 already allows it, and v2 lets family
  read them. The server needs no Firebase key at all.

## Server memory (step 6.18), not in Firebase

The doctor's PDF asks for a multimedia database that "stores frames with text, objects and
time, and finds them by time or by meaning". It lives on the AI server, which sees every photo:

```
server/memory.db   (SQLite, in .gitignore, never on GitHub)
frames: id, session, at (time), said (the sentence), read (OCR text of signs/papers),
        objects (json, with boxes), vector (multilingual meaning vector), jpeg (480 px,
        FACES BLURRED; no picture at all if the faces were not checked), width, height
```

- Only **useful** frames: sharp (not shaky), new (the scene changed), informative (objects found);
  at most one every 3 s per session, plus the text read later by OCR.
- **Deleted after 7 days** (checked every hour), or at once from the search page.
- **Search by meaning:** `sentence-transformers/paraphrase-multilingual-MiniLM-L12-v2`
  ("exit" also finds "sortie" and "مخرج"); without it, a word search.
- **Questions about the past** (/ask, /command): "what was written on the door I just passed?",
  "شو كان مكتوب؟", "did I pass a bin?" -> the best frame of the session in the last 30 minutes.
- **Search page:** `http://<server>:8000/memory`, opened from the dashboard menu "Search frames".
