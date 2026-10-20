# API contract v1

Agreement between the mobile app (Joe) and the AI server (Mohamad).
Change it only when both agree.

## Basics
- Server address while developing: `http://LAPTOP-IP:8000`
- Languages: `en`, `ar`, `fr`
- Photo sent: JPEG, longest side 640 px
- The phone sends a photo every 2 seconds, and never sends a new one while waiting for the last answer.
- Max wait: 5 s for /describe, 8 s for /ask. After 2 s the phone says "One moment".
  After the max wait it says "The assistant is not responding" and tries again with the next photo.
- Target speed: /describe under 1.5 s, /ask under 3 s.

## GET /health
Checks the server is running.

Answer:
```json
{ "status": "ok" }
```

## POST /describe
The app sends a photo every 2 seconds, or when the user taps.

Sends (form-data):
- `image`: the photo
- `language`: `en`, `ar` or `fr`
- `session_id`: e.g. `2026-10-20_14-30-00`
- `trigger`: `auto` or `tap`

Answer:
```json
{
  "text": "In front of you: 1 table and 5 chairs. A chair is about 1 meter to your left.",
  "scene_changed": true,
  "alert": null,
  "objects": [
    { "name": "Chair", "position": "left", "distance_m": 1.0,
      "box": [0.08, 0.45, 0.26, 0.85], "hazard": false }
  ],
  "timing_ms": { "total": 120 }
}
```

- `text`: the sentence the phone speaks and shows, in the requested language.
- `scene_changed`: `false` if nothing changed; the phone stays quiet (unless the user tapped).
- `alert`: `null`, or `{ "level": "stop" or "careful", "text": "Stop. Stairs going down, about 1 meter ahead." }`.
  An alert is always spoken first, even if `scene_changed` is `false`.
- `objects`: closest first.
- `box`: [left, top, right, bottom] as fractions of the photo (0 to 1).
- `timing_ms`: how long the server took, for the results in the report.

## POST /ask
The user double-taps and asks a question by voice.

Sends (form-data):
- `image`: the photo taken when the question started
- `audio`: the spoken question
- `language`: `en`, `ar` or `fr`
- `session_id`: same as above

Answer:
```json
{
  "question": "Where is the door?",
  "text": "The door is on your right, about 3 meters away.",
  "understood": true,
  "reason": null,
  "timing_ms": { "total": 1600 }
}
```

If the question is not understood, `understood` is `false` and `reason` says why:
- `"unclear"`: the app says "I did not catch that. Double-tap and ask again."
- `"unsupported_language"`: the app says "Please ask in English, Arabic or French."

## Errors
| Code | Meaning | What the app does |
| --- | --- | --- |
| 400 | Bad photo, bad audio, or unknown language | Says "Hold the phone still" |
| 503 | Server still loading | Waits 2 s and tries again |
| No answer in 5 s (/describe) or 8 s (/ask) | Server down or too slow | Says "The assistant is not responding" and tries again with the next photo |

Error body:
```json
{ "error": "short_code", "message": "Readable explanation" }
```