# Firebase structure (version 1.1)

## Firestore

```
users/{uid}
    name, email, createdAt, lastSeenAt
    settings: { language, askMode, intervalSec, speed, detail, alerts, vibration, askBeforeStartingCamera }
    family: [ "email@example.com" ]

users/{uid}/sessions/{sessionId}
    startedAt, endedAt, language, device
    live            true while the camera is open
    lastAt          updated at least every 30 s while live (heartbeat)
    lastText        the last sentence spoken (for "Watch live" on the web)
    counts: { descriptions, questions, alerts }

users/{uid}/sessions/{sessionId}/events/{eventId}
    type: "description" | "question" | "alert"
    time
    text            the sentence that was spoken
    question        only for type "question"
    alertLevel      only for type "alert": "stop" | "careful"
    objects: [ { name, position, distance_m, hazard, confidence } ]
    snapshotPath    path in Storage
    timingMs: { total, detection, depth, caption, speech }
```

`sessionId` is the start time, e.g. `2026-10-17_14-20-05`, so sessions sort by date naturally.
A new session starts each time the camera opens, including after the app comes back from the background.

A session counts as **live** on the web only if `live == true` **and** `lastAt` is less than 60 s old
(if the app is killed, `endedAt` is never written, but `lastAt` stops moving).

## Storage

```
users/{uid}/sessions/{sessionId}/{eventId}.jpg
```

Spoken audio is not stored. The dashboard replays any answer from its `text` with text-to-speech.

## Who writes

| Data | Written by |
| --- | --- |
| `users/{uid}` and `settings` | Mobile app, and the web dashboard's Settings page |
| `sessions/{sessionId}` | Mobile app |
| `events` and snapshots | Server |
| Everything | Read by the web dashboard |

Security rules: `docs/firestore.rules`.
- v1 (step 5.5): a user reads and writes only their own `users/{uid}` and everything inside it.
- Next (partner, step 5.6 / web step 6): family members listed in `family` can read but not write; the server writes events with the Admin SDK.
