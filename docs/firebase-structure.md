# Firebase structure (version 1.4)

## Firestore

```
users/{uid}
    name, email, createdAt, lastSeenAt
    settings: { language, speed, receiveBy, vibration, askMode, detail, alerts, haptics,
                intervalSec, askBeforeStartingCamera, letFamilyWatch, setupDone, morseSpeed }
    family: [ ]     (old, not used: family access is in invites/ and access/ below)

users/{uid}/sessions/{sessionId}
    startedAt, endedAt, language, device
    live            true while the camera is open
    lastAt          updated at least every 30 s while live (heartbeat)
    lastText        the last sentence spoken (for "Watch live" on the web)
    counts: { descriptions, questions, alerts }

users/{uid}/sessions/{sessionId}/watchers/{memberUid}   (step 6.5c)
    name, since     someone watching this session live on the web (deleted when they leave)

users/{uid}/sessions/{sessionId}/live/now                  (step 6.5d)
    image (small JPEG, 360 px), at, text, alert { level, text }, objects, language
    written by the phone after each description ONLY while someone watches;
    replaced every time, deleted when nobody watches or the session ends

users/{uid}/sessions/{sessionId}/events/{eventId}
    type: "description" | "question" | "alert"
    time
    text            the sentence that was spoken
    question        only for type "question"
    alertLevel      only for type "alert": "stop" | "careful"
    objects: [ { name, position, distance_m, hazard, confidence } ]
    snapshotPath    path in Storage
    timingMs: { total, detection, depth, caption, speech }

invites/{ownerUid}_{email}            (step 6.5) the owner invites someone by email
    ownerUid, ownerName, email (small letters), createdAt

access/{ownerUid}_{memberUid}         (step 6.5) created when the invited person accepts
    ownerUid, ownerName, memberUid, memberEmail, memberName, since
```

Settings values: `language` en/ar/fr · `speed` slow/normal/fast · `receiveBy` voice/vibration/both
(`vibration` = receiveBy is not voice) · `askMode` doubleTap/holdButton/volumeButton · `detail` short/detailed ·
`intervalSec` 0 (off), 2, 3, 5 · `morseSpeed` slow/normal/fast · the others are true/false.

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
| `invites` | Web dashboard (the owner, Settings → Family access) |
| `access` | Web dashboard (the family member, when accepting) |
| `sessions/{sessionId}` | Mobile app |
| `events` and snapshots | Server |
| Everything | Read by the web dashboard |

Security rules: `docs/firestore.rules`.
- v1 (step 5.5): a user reads and writes only their own `users/{uid}` and everything inside it.
- v2.2 (step 6.5d): family reads sessions and events; the live picture only while `letFamilyWatch` is on.
- v2.1 (step 6.5c): a family member may add themselves to `watchers` of a session, only if the owner's
  `settings.letFamilyWatch` is not false.
- v2 (step 6.5): a family member with an `access/{ownerUid}_{memberUid}` document can **read** the owner's
  profile and sessions, never write. Accepting needs an invite for the member's own **verified** email.
- Next (step 5.6): the server writes events with the Admin SDK (it is not limited by these rules).
