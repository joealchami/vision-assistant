"""Step 6.20: the live video pages served by the server.

LIVE  at http://<laptop>:8000/live       watch a phone's camera live (faces blurred by the server).
      Opened from the web dashboard (menu "Live video"), like the frame search page.
SEND  at http://localhost:8000/live/send  TEST ONLY: streams the laptop's webcam as if it were a
      phone, to check the server part before the phone app streams (step 6.20b).
      (A browser allows the camera only on https or on localhost.)"""

_STYLE = r"""
  :root { --navy:#142B4A; --teal:#087F8C; --tint:#E3F3F4; --bg:#F1F5F9; --ink:#1F2937; --muted:#64748B;
          --line:#E2E8F0; --red:#B42318; --redtint:#FDECEA; --green:#067647; --white:#fff; }
  * { box-sizing: border-box; }
  body { margin:0; font-family: Inter, "Segoe UI", Roboto, Arial, sans-serif; background:var(--bg); color:var(--ink); }
  header { background:var(--navy); color:var(--white); padding:20px max(16px,4vw); }
  header h1 { margin:0; font-size:22px; }
  header p { margin:4px 0 0; color:#C7D2E0; font-size:14px; }
  main { padding:20px max(16px,4vw) 40px; max-width:1000px; margin:0 auto; }
  .bar { display:flex; flex-wrap:wrap; gap:10px; align-items:end; background:var(--white);
         border:1px solid var(--line); border-radius:16px; padding:16px; }
  label { display:flex; flex-direction:column; gap:4px; font-size:13px; color:var(--muted); }
  select, input { font:inherit; font-size:15px; padding:10px 12px; border:1px solid var(--line);
                  border-radius:10px; background:var(--white); color:var(--ink); min-width:min(320px,100%); }
  button { font:inherit; font-weight:600; border:0; border-radius:10px; padding:11px 18px; cursor:pointer;
           background:var(--teal); color:var(--white); }
  button.light { background:var(--white); color:var(--red); border:1px solid var(--red); }
  button:disabled { opacity:.5; cursor:default; }
  button:focus-visible, select:focus-visible, input:focus-visible { outline:3px solid #7DD3DB; outline-offset:2px; }
  .screen { margin-top:16px; background:#0B1220; border-radius:16px; overflow:hidden; aspect-ratio:4/3;
            display:flex; align-items:center; justify-content:center; position:relative; }
  video { width:100%; height:100%; object-fit:contain; display:block; background:#0B1220; }
  .empty { position:absolute; inset:0; display:flex; align-items:center; justify-content:center; text-align:center;
           color:#CBD5E1; padding:24px; font-size:15px; }
  .pill { position:absolute; top:12px; left:12px; background:var(--red); color:var(--white); font-weight:700;
          font-size:12px; padding:4px 10px; border-radius:8px; display:none; }
  .privacy { position:absolute; top:12px; right:12px; background:rgba(255,255,255,.9); color:var(--navy);
             font-size:12px; padding:4px 10px; border-radius:8px; }
  #status { font-size:13px; color:var(--muted); margin:12px 2px; }
"""

LIVE = r"""<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Vision Assistant · Live video</title>
<style>""" + _STYLE + r"""</style>
</head>
<body>
<header>
  <h1>Live video</h1>
  <p>What the phone's camera sees now, streamed with WebRTC. Faces are blurred by the server. Nothing is recorded.</p>
</header>
<main>
  <div class="bar">
    <label for="session">Phone streaming now
      <select id="session"><option value="">Looking for phones…</option></select>
    </label>
    <button id="watch" type="button" disabled>Watch</button>
    <button id="stop" type="button" class="light" disabled>Stop</button>
  </div>
  <div class="screen">
    <video id="video" autoplay playsinline muted></video>
    <div class="empty" id="empty">No phone is streaming. Start the camera in the app (live video on), then choose it above.</div>
    <span class="pill" id="pill">LIVE</span>
    <span class="privacy">Faces blurred</span>
  </div>
  <div id="status" role="status" aria-live="polite"></div>
</main>
<script>
const $ = (id) => document.getElementById(id);
let pc = null, watching = "";

function ago(t) {
  const s = Math.max(0, Math.round(Date.now() / 1000 - t));
  return s < 60 ? `${s} s` : `${Math.round(s / 60)} min`;
}

async function refresh() {
  let list = [];
  try { list = await (await fetch("stream/sessions")).json(); } catch (e) { $("status").textContent = "The server does not answer."; return; }
  const keep = $("session").value;
  $("session").innerHTML = list.length
    ? list.map((s) => `<option value="${s.session}">Phone ${s.session.slice(0, 8)} · since ${ago(s.since)} · ${s.fps} fps${s.receiving ? "" : " · no picture"}</option>`).join("")
    : `<option value="">No phone is streaming</option>`;
  if (list.some((s) => s.session === keep)) $("session").value = keep;
  $("watch").disabled = !list.length;
  if (!list.length && !watching) $("empty").style.display = "flex";
  if (watching && !list.some((s) => s.session === watching)) stop("The phone stopped streaming.");
}

function waitForCandidates(peer) {
  if (peer.iceGatheringState === "complete") return Promise.resolve();
  return new Promise((done) => {
    const check = () => { if (peer.iceGatheringState === "complete") { peer.removeEventListener("icegatheringstatechange", check); done(); } };
    peer.addEventListener("icegatheringstatechange", check);
    setTimeout(done, 2000);
  });
}

async function watch() {
  const session = $("session").value;
  if (!session) return;
  stop();
  $("status").textContent = "Connecting…";
  pc = new RTCPeerConnection();
  pc.addTransceiver("video", { direction: "recvonly" });
  pc.ontrack = (e) => {
    $("video").srcObject = e.streams[0] || new MediaStream([e.track]);
    $("empty").style.display = "none";
    $("pill").style.display = "block";
    $("status").textContent = `Watching phone ${session.slice(0, 8)}.`;
  };
  pc.onconnectionstatechange = () => {
    if (pc && ["failed", "disconnected"].includes(pc.connectionState)) stop("The connection was lost.");
  };
  await pc.setLocalDescription(await pc.createOffer());
  await waitForCandidates(pc);
  const res = await fetch("stream/view", {
    method: "POST", headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ session, sdp: pc.localDescription.sdp, type: pc.localDescription.type }),
  });
  if (!res.ok) { stop("This phone is not streaming any more."); return; }
  await pc.setRemoteDescription(await res.json());
  watching = session;
  $("stop").disabled = false;
}

function stop(message) {
  if (pc) { pc.close(); pc = null; }
  watching = "";
  $("video").srcObject = null;
  $("pill").style.display = "none";
  $("empty").style.display = "flex";
  $("stop").disabled = true;
  if (message) $("status").textContent = message;
}

$("watch").addEventListener("click", watch);
$("stop").addEventListener("click", () => stop("Stopped."));
refresh();
setInterval(refresh, 3000);
</script>
</body>
</html>
"""

SEND = r"""<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Vision Assistant · Stream test</title>
<style>""" + _STYLE + r"""</style>
</head>
<body>
<header>
  <h1>Stream test (laptop webcam)</h1>
  <p>Test only: sends this computer's webcam to the server as if it were the phone. Open /live in another tab to watch it.</p>
</header>
<main>
  <div class="bar">
    <button id="start" type="button">Start streaming</button>
    <button id="stop" type="button" class="light" disabled>Stop</button>
  </div>
  <div class="screen">
    <video id="video" autoplay playsinline muted></video>
    <div class="empty" id="empty">Not streaming.</div>
    <span class="pill" id="pill">SENDING</span>
    <span class="privacy">Own camera, not blurred here</span>
  </div>
  <div id="status" role="status" aria-live="polite"></div>
</main>
<script>
const $ = (id) => document.getElementById(id);
let pc = null, camera = null;
const session = "laptop-test";

function waitForCandidates(peer) {
  if (peer.iceGatheringState === "complete") return Promise.resolve();
  return new Promise((done) => {
    const check = () => { if (peer.iceGatheringState === "complete") { peer.removeEventListener("icegatheringstatechange", check); done(); } };
    peer.addEventListener("icegatheringstatechange", check);
    setTimeout(done, 2000);
  });
}

async function start() {
  try {
    camera = await navigator.mediaDevices.getUserMedia({ video: { width: 640, height: 480 }, audio: false });
  } catch (e) { $("status").textContent = "No camera: " + e.message; return; }
  $("video").srcObject = camera;
  $("empty").style.display = "none";
  pc = new RTCPeerConnection();
  camera.getTracks().forEach((t) => pc.addTrack(t, camera));
  await pc.setLocalDescription(await pc.createOffer());
  await waitForCandidates(pc);
  const res = await fetch("../stream/phone", {
    method: "POST", headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ session_id: session, sdp: pc.localDescription.sdp, type: pc.localDescription.type }),
  });
  if (!res.ok) { $("status").textContent = "The server refused: " + (await res.text()); stop(); return; }
  await pc.setRemoteDescription(await res.json());
  $("pill").style.display = "block";
  $("start").disabled = true; $("stop").disabled = false;
  $("status").textContent = `Streaming as "${session}". Open /live in another tab.`;
}

function stop() {
  if (pc) { pc.close(); pc = null; }
  if (camera) { camera.getTracks().forEach((t) => t.stop()); camera = null; }
  $("video").srcObject = null;
  $("pill").style.display = "none";
  $("empty").style.display = "flex";
  $("start").disabled = false; $("stop").disabled = true;
}

$("start").addEventListener("click", start);
$("stop").addEventListener("click", () => { stop(); $("status").textContent = "Stopped."; });
</script>
</body>
</html>
"""
