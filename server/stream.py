"""
Step 6.20: the phone's camera streamed LIVE to the server with WebRTC (doctor's requirement:
"stream the phone camera live to the server - WebRTC, RTSP or HLS").

    phone (or a test page) --WebRTC video--> server --WebRTC video, faces blurred--> live page

- The server keeps the newest frame of each live session (step 6.20c: /describe can use it
  instead of a separate photo).
- Privacy (doctor's rule): the live page NEVER gets a raw frame. Faces are found with YuNet
  (faces.py) a few times per second and pixelated in every frame sent. Until the first check,
  or if faces cannot be checked, the WHOLE picture is pixelated. Nothing is recorded.
- Why the live page is served by THIS server (like the frame search page): the dashboard is
  https, the server is http on the Wi-Fi, so the browser forbids the dashboard to talk to it.
  The dashboard opens http://<server>/live in a new tab instead.

Needs: python -m pip install aiortc
"""
import asyncio
import time

import cv2
from aiortc import RTCPeerConnection, RTCSessionDescription, VideoStreamTrack
from aiortc.mediastreams import MediaStreamError
from av import VideoFrame
from fastapi.concurrency import run_in_threadpool

import faces as face_finder

FACE_CHECK_EVERY = 0.25   # s between two face checks of a live stream (YuNet ~30 ms)
FACE_KEEP = 1.0           # s a face box stays blurred (people move between two checks)
FACE_PAD = 0.40           # the blurred square is 40% bigger than the face
OLD_FRAME = 3.0           # s: an older frame means the phone stopped sending

_lives: dict = {}         # session_id -> Live
_peers: set = set()       # every open connection (closed on shutdown)


class Live:
    """One phone streaming now."""

    def __init__(self, session: str):
        self.session = session
        self.frame = None              # the newest av.VideoFrame
        self.at = 0.0                  # when it arrived
        self.started = time.time()
        self.frames = 0
        self.new_frame = asyncio.Event()
        self.boxes = []                # [(at, [l, t, r, b] fractions)]
        self.checked_at = 0.0
        self.checking = False
        self.can_check = True          # False if no face finder could run
        self.viewers = 0
        self.peer = None

    def fps(self) -> float:
        seconds = max(1e-3, time.time() - self.started)
        return round(self.frames / seconds, 1)


FACE_BLOCKS = 6           # a face becomes 6 blocks wide: nobody can be recognized (step 6.20b)


def _pixelate(img, x0, y0, x1, y1, across):
    """The area becomes `across` big blocks wide."""
    region = img[y0:y1, x0:x1]
    h, w = region.shape[:2]
    if h < 2 or w < 2:
        return
    across = max(1, min(across, w))
    small = cv2.resize(region, (across, max(1, round(across * h / w))), interpolation=cv2.INTER_AREA)
    img[y0:y1, x0:x1] = cv2.resize(small, (w, h), interpolation=cv2.INTER_NEAREST)


def _private(img, live: Live):
    """Pixelate the faces of the last second. Not checked yet / cannot check -> everything."""
    h, w = img.shape[:2]
    if not live.can_check or live.checked_at == 0:
        _pixelate(img, 0, 0, w, h, 24)                  # 24 blocks wide: only shapes
        return img
    now = time.time()
    for at, (l, t, r, b) in live.boxes:
        if now - at > FACE_KEEP:
            continue
        pad_x, pad_y = (r - l) * FACE_PAD, (b - t) * FACE_PAD
        _pixelate(img, int(max(0, (l - pad_x) * w)), int(max(0, (t - pad_y) * h)),
                  int(min(w, (r + pad_x) * w)), int(min(h, (b + pad_y) * h)), FACE_BLOCKS)
    return img


async def _check_faces(live: Live, frame):
    live.checking = True
    try:
        found = await run_in_threadpool(face_finder.find_faces, frame.to_image())
        now = time.time()
        if found is None:
            live.can_check = False
        else:
            live.can_check = True
            live.boxes = [(at, box) for at, box in live.boxes if now - at <= FACE_KEEP]
            live.boxes += [(now, box) for box in found]
        live.checked_at = now
    finally:
        live.checking = False


async def _receive(live: Live, track):
    """Read the phone's video: keep the newest frame, check faces a few times per second."""
    try:
        while True:
            frame = await track.recv()
            live.frame, live.at = frame, time.time()
            live.frames += 1
            event, live.new_frame = live.new_frame, asyncio.Event()
            event.set()                                   # wake the live pages
            if not live.checking and live.at - live.checked_at >= FACE_CHECK_EVERY:
                asyncio.ensure_future(_check_faces(live, frame))
    except MediaStreamError:
        pass
    finally:
        if _lives.get(live.session) is live:
            print(f"Stream: {live.session[:8]} stopped ({live.frames} frames)")
            _lives.pop(live.session, None)


class BlurredTrack(VideoStreamTrack):
    """What a live page receives: the phone's frames, faces pixelated."""

    def __init__(self, session: str):
        super().__init__()
        self.session = session
        self.last = None

    async def recv(self):
        while True:
            live = _lives.get(self.session)
            if live is None:
                raise MediaStreamError
            if live.frame is not None and live.frame is not self.last:
                break
            try:
                await asyncio.wait_for(live.new_frame.wait(), timeout=OLD_FRAME)
            except asyncio.TimeoutError:
                if self.session not in _lives:
                    raise MediaStreamError
        frame = self.last = live.frame
        img = await run_in_threadpool(lambda: _private(frame.to_ndarray(format="bgr24"), live))
        out = VideoFrame.from_ndarray(img, format="bgr24")
        out.pts, out.time_base = await self.next_timestamp()
        return out


def _watch(peer: RTCPeerConnection, on_end=None):
    _peers.add(peer)

    @peer.on("connectionstatechange")
    async def _changed():
        if peer.connectionState in ("failed", "closed", "disconnected"):
            await peer.close()
            _peers.discard(peer)
            if on_end:
                on_end()


async def phone_offer(session: str, sdp: str, kind: str) -> dict:
    """The phone (or the test page) starts streaming. -> the server's answer {sdp, type}."""
    old = _lives.get(session)
    if old and old.peer:
        await old.peer.close()
    live = Live(session)
    _lives[session] = live
    peer = RTCPeerConnection()
    live.peer = peer
    _watch(peer)

    @peer.on("track")
    def _track(track):
        if track.kind == "video":
            print(f"Stream: {session[:8]} started")
            asyncio.ensure_future(_receive(live, track))

    await peer.setRemoteDescription(RTCSessionDescription(sdp=sdp, type=kind))
    answer = await peer.createAnswer()
    await peer.setLocalDescription(answer)
    return {"sdp": peer.localDescription.sdp, "type": peer.localDescription.type}


async def viewer_offer(session: str, sdp: str, kind: str) -> dict:
    """A live page wants to watch a session. -> the server's answer {sdp, type}."""
    live = _lives.get(session)
    if live is None:
        raise KeyError(session)
    peer = RTCPeerConnection()
    live.viewers += 1

    def _gone():
        live.viewers = max(0, live.viewers - 1)

    _watch(peer, _gone)
    await peer.setRemoteDescription(RTCSessionDescription(sdp=sdp, type=kind))
    for transceiver in peer.getTransceivers():
        if transceiver.kind == "video":
            peer.addTrack(BlurredTrack(session))
    answer = await peer.createAnswer()
    await peer.setLocalDescription(answer)
    return {"sdp": peer.localDescription.sdp, "type": peer.localDescription.type}


def sessions() -> list:
    now = time.time()
    return [{"session": s, "since": live.started, "fps": live.fps(), "viewers": live.viewers,
             "receiving": live.frame is not None and now - live.at < OLD_FRAME}
            for s, live in sorted(_lives.items(), key=lambda kv: -kv[1].started)]


def latest_photo(session: str, max_age: float = 1.5):
    """Step 6.20c: the newest frame of a live session as a PIL image, or None."""
    live = _lives.get(session)
    if live is None or live.frame is None or time.time() - live.at > max_age:
        return None
    return live.frame.to_image()


async def close_all():
    await asyncio.gather(*(peer.close() for peer in list(_peers)), return_exceptions=True)
    _peers.clear()
    _lives.clear()
