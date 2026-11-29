# Vision Assistant

A phone app that helps blind and visually impaired people understand what is in front of them.
The phone streams its camera to an AI server running on a laptop. The server finds obstacles,
reads text, and answers spoken questions out loud, in **English, Arabic or French**. A web
dashboard lets the user or their family see the live status, the history of each session and
the stored frames.

> University project for **Multimedia Database and Image Processing**, Fall 2026/2027.
> Team: **Joe Al Chami** and **Mohamad Fakih**.

---

## What it does

| Feature | How |
|---|---|
| **Live camera to the server** | WebRTC video stream from the phone (`aiortc` on the server). A photo-only mode can be used instead (setting). |
| **Speaks without being asked** | A short description every few seconds, and warnings for close obstacles ("Stop, chair right in front of you"). |
| **Object detection and distance** | Our own YOLO model (`nav_v1`, 18 classes for walking: person, chair, table, door, stairs, car, couch, sign, ...) + Depth Anything V2 (metric indoor) for meters. |
| **Reads text** | EasyOCR (English, French, Arabic): signs automatically, a paper when asked ("read this paper"). |
| **Spoken questions** | faster-whisper (speech to text). Voice control works hands-free ("what is in front of me?", "repeat", "faster", "speak Arabic", ...). |
| **Keeps useful frames** | Only sharp, new frames with something in them are stored, with the objects, the text read and the time (SQLite). |
| **Search by time or by meaning** | Multilingual sentence embeddings (`paraphrase-multilingual-MiniLM-L12-v2`): "chair" also finds "كرسي". Questions about the past ("what was written on the paper I just passed?") are answered from the stored frames. |
| **Vision-language model** | SmolVLM-256M (local, on the CPU) answers what the rules cannot ("what color is the couch?", "is the door open?"), using only what the camera saw. Questions in Arabic/French are translated by Whisper, answers back with MarianMT. |
| **Honest answers** | Says "I'm not sure" when the evidence is weak (blurry photo, low confidence, the VLM hesitating). It **never** says that something is safe. |
| **Bad photos** | Detects dark, blurry or covered photos and tells the user; dark or soft photos are improved first (gamma, CLAHE, sharpening). |
| **Web dashboard** | Live status, sessions timeline (every description, question and alert), past Q&A, statistics, replay video made from the kept pictures, settings, family access, **live video** and **frame search** pages. |

## Privacy and ethics

- **No face recognition.** Faces are only *found* so that they can be **blurred** (YuNet). This happens in everything that is stored or shown: the server's frame memory, the live video page, the replay pictures and the downloads.
- If faces cannot be checked, nothing is saved, and the live video is fully pixelated.
- **No voice recordings are kept.** Audio is transcribed and dropped.
- Pictures for replay are **off by default** (opt-in) and deleted after **7 days**. The server's frame memory also keeps 7 days. The user can delete everything from the dashboard.
- Tests are done only with people who agreed to it.

## Architecture

```mermaid
flowchart LR
  P["Phone app (Flutter)<br/>camera · microphone · speech"]
  S["AI server (FastAPI, laptop)<br/>YOLO · depth · OCR · Whisper<br/>face blur · SmolVLM · translation"]
  M[("Frame memory<br/>SQLite + embeddings")]
  F[("Firestore")]
  W["Web dashboard<br/>Flutter Web, Firebase Hosting"]
  P -- "live video (WebRTC)" --> S
  P -- "photo + question audio (HTTP)" --> S
  S -- "text to speak" --> P
  S --> M
  P -- "sessions, events, settings" --> F
  W <--> F
  W -. "opens /live and /memory in a new tab" .-> S
```

The phone and the laptop must be on the **same Wi-Fi** (or the phone's hotspot). The dashboard is
served over https, and a browser does not let an https page call an http server on the local
network, so the server's own pages (`/live`, `/memory`) open in a new tab from the dashboard.

## Repository

```
mobile/   Flutter app for Android (the user's app)
web/      Flutter Web dashboard (Firebase Hosting)
server/   FastAPI AI server (Python)
ai/       AI model work (dataset and training of the YOLO model)
docs/     API contract, Firebase structure, Firestore security rules
runs/     training output of the YOLO model (weights are not in Git)
```

Not in Git on purpose: model weights (`*.pt`, `*.onnx`), datasets, `.env`, Firebase config files
(`google-services.json`, `firebase_options.dart`, `firebase.json`, `.firebaserc`), the server's
`memory.db`, and voice recordings.

## Run it

### 1. AI server (Windows, Python 3.12)

```powershell
cd server
python -m venv .venv
.venv\Scripts\Activate.ps1
python -m pip install -r requirements.txt
$env:WHISPER_MODEL="base"          # "small" = better Arabic, slower
python -m uvicorn main:app --host 0.0.0.0 --port 8000
```

- Put the YOLO weights `nav_v1.pt` in `server/` (shared separately, not in Git).
- The first start downloads the other models (Whisper, depth, OCR, face detector, embeddings, SmolVLM, translation), about 3 GB in total. Later starts are fast.
- Wait for `YOLO + depth + OCR + Whisper ready`, then `Memory: meaning search ready`, `VLM: ready` and `Translator: ready`.
- Allow port 8000 in the Windows firewall, and find the laptop's address with `ipconfig`.
- `$env:VLM="off"` starts the server without the vision-language model.

Main packages (tested versions): torch 2.14.1, ultralytics 8.4, transformers 5.22.1,
faster-whisper 1.2.1, easyocr 1.7.2, sentence-transformers 6.3.0, sentencepiece 0.2.3,
aiortc 1.17.0, av 19.0.2, opencv-python 5.0, fastapi 0.156, uvicorn 0.54.

### 2. Phone app (Flutter 3.41.6)

```powershell
cd mobile
flutterfire configure                # creates firebase_options.dart for your Firebase project
flutter build apk --release
```

Install `build/app/outputs/flutter-apk/app-release.apk` on the phone. In the app's settings, set
the **AI server address** to `http://<laptop address>:8000`.

### 3. Web dashboard

```powershell
cd web
flutter build web
firebase deploy --only hosting
```

The Firestore rules are in `docs/firestore.rules`.

## Server pages and API

| Path | What |
|---|---|
| `POST /describe` | A photo -> what is in front, alerts, objects with distance, text read |
| `POST /ask` | A spoken question + photo -> the answer |
| `POST /command` | Voice control: a command ("faster", "repeat", ...) or a question |
| `POST /stream/phone`, `POST /stream/view` | WebRTC: the phone sends its video, a page watches it |
| `GET /live` | Live video page (faces blurred) |
| `GET /memory` | Frame search page (by meaning, session, time) |
| `GET /memory/search`, `/memory/status`, `/memory/sessions`, `/memory/frame/{id}.jpg`, `POST /memory/forget` | Frame memory API |
| `GET /health`, `/vlm/status` | Server and model status |

Details: [`docs/api-contract.md`](docs/api-contract.md) and [`docs/firebase-structure.md`](docs/firebase-structure.md).

## Tests

```powershell
cd server
python run_tests.py          # answers on test photos
python eval_photos.py        # detection on labelled photos
python calibrate.py          # distance calibration (photos at 1, 1.5, 2, 3 m)
python vlm.py photo.jpg      # the vision-language model alone (speed + answers)
python listener.py question.m4a   # Whisper alone
```

The results (speed, search quality, answer accuracy, user feedback) are in the project report.

## Known limits

- Everything runs on a laptop CPU: an answer takes about 1 to 7 seconds.
- Stairs and open doors are not reliably detected yet by our YOLO model (more training photos needed).
- SmolVLM-256M is small: correct on colours and simple facts, less reliable on yes/no questions. Then it says "I'm not sure".
- The phone and the server must be on the same network.

## Team responsibilities

- **Joe Al Chami**: frontend, UX and media (`mobile/`, `web/`, Firebase), and the later AI server steps listed below.
- **Mohamad Fakih**: AI and backend (`server/`, `ai/`): the first version of the AI server and the YOLO model.

| | Joe Al Chami | Mohamad Fakih |
|---|---|---|
| Mobile app | Flutter app: camera, live screen, voice control, text to speech, settings, accessibility (TalkBack), sessions and history, face blur on the phone, live video (WebRTC) | |
| Web dashboard | Flutter Web: live status, sessions timeline, replay video, statistics, family access, settings, Live video and Search frames | |
| Firebase | Authentication, Firestore structure and security rules, Hosting | |
| AI server, first version | | FastAPI server, YOLO dataset and training (`nav_v1`), depth and distance calibration, OCR, Whisper questions, photo quality and light checks, answer rules, detection smoothing, test scripts |
| AI server, later steps | Face blurring, dark and blurry photo improvement, "I'm not sure" answers, frame memory and search by meaning, vision-language model, WebRTC streaming, translation | |
| Together | API contract, testing on the real phone, report, presentation | |
