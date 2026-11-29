"""Step 6.18: the search page of the memory (multimedia database), at http://<laptop>:8000/memory
Opened from the web dashboard (menu "Search frames"). Search by meaning or by time.
Pictures always have the faces blurred (step 6.15)."""

HTML = r"""<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Vision Assistant · Frame search</title>
<style>
  :root { --navy:#142B4A; --teal:#087F8C; --tint:#E3F3F4; --bg:#F1F5F9; --ink:#1F2937; --muted:#64748B;
          --line:#E2E8F0; --red:#B42318; --redtint:#FDECEA; --white:#fff; }
  * { box-sizing: border-box; }
  body { margin:0; font-family: Inter, "Segoe UI", Roboto, Arial, sans-serif; background:var(--bg); color:var(--ink); }
  header { background:var(--navy); color:var(--white); padding:20px max(16px,4vw); }
  header h1 { margin:0; font-size:22px; }
  header p { margin:4px 0 0; color:#C7D2E0; font-size:14px; }
  main { padding:20px max(16px,4vw) 40px; max-width:1200px; margin:0 auto; }
  form { display:flex; flex-wrap:wrap; gap:10px; align-items:end; background:var(--white);
         border:1px solid var(--line); border-radius:16px; padding:16px; }
  label { display:flex; flex-direction:column; gap:4px; font-size:13px; color:var(--muted); }
  input, select { font:inherit; font-size:15px; padding:10px 12px; border:1px solid var(--line);
                  border-radius:10px; background:var(--white); color:var(--ink); }
  #q { min-width:min(420px, 100%); }
  button { font:inherit; font-weight:600; border:0; border-radius:10px; padding:11px 18px; cursor:pointer;
           background:var(--teal); color:var(--white); }
  button.light { background:var(--white); color:var(--red); border:1px solid var(--red); }
  button:focus-visible, input:focus-visible, select:focus-visible { outline:3px solid #7DD3DB; outline-offset:2px; }
  .hint { color:var(--muted); font-size:13px; margin:10px 2px 18px; }
  .examples button { background:var(--tint); color:var(--teal); padding:6px 12px; font-weight:500; margin:2px; }
  #grid { display:grid; grid-template-columns:repeat(auto-fill, minmax(260px, 1fr)); gap:14px; }
  .card { background:var(--white); border:1px solid var(--line); border-radius:14px; overflow:hidden;
          display:flex; flex-direction:column; min-width:0; }
  .pic { aspect-ratio:4/3; background:#CBD5E1; display:flex; align-items:center; justify-content:center;
         color:var(--muted); font-size:13px; }
  .pic img { width:100%; height:100%; object-fit:cover; display:block; }
  .body { padding:12px 14px; display:flex; flex-direction:column; gap:6px; }
  .time { font-size:12px; color:var(--muted); display:flex; justify-content:space-between; gap:8px; }
  .said { font-size:14px; }
  .read { font-size:14px; background:#FFF7D6; border-radius:8px; padding:6px 8px; }
  .chips { display:flex; flex-wrap:wrap; gap:4px; }
  .chip { font-size:12px; background:var(--bg); border-radius:6px; padding:2px 7px; }
  .chip.danger { background:var(--redtint); color:var(--red); font-weight:600; }
  .score { color:var(--teal); font-weight:600; }
  #status { font-size:13px; color:var(--muted); margin:14px 2px; }
  .empty { background:var(--white); border:1px dashed var(--line); border-radius:14px; padding:28px; text-align:center; color:var(--muted); }
</style>
</head>
<body>
<header>
  <h1>Frame search</h1>
  <p>The useful frames the server kept (sharp, new, with something in them). Faces are blurred. Kept 7 days.</p>
</header>
<main>
  <form id="form" role="search">
    <label for="q">Search by meaning (any language)
      <input id="q" name="q" placeholder="exit, مخرج, a chair on the left, the sign near the door…" autocomplete="off">
    </label>
    <label for="session">Session
      <select id="session"><option value="">All sessions</option></select>
    </label>
    <label for="minutes">When
      <select id="minutes">
        <option value="0">Any time</option><option value="10">Last 10 minutes</option>
        <option value="60">Last hour</option><option value="1440">Last 24 hours</option>
      </select>
    </label>
    <button type="submit">Search</button>
    <button type="button" id="latest" class="light" style="color:var(--teal);border-color:var(--teal)">Latest frames</button>
    <button type="button" id="forget" class="light">Delete these frames…</button>
  </form>
  <div class="hint examples">Try:
    <button type="button">exit</button><button type="button">مخرج</button><button type="button">sortie</button>
    <button type="button">a door</button><button type="button">a person on the right</button><button type="button">stairs</button>
  </div>
  <div id="status" aria-live="polite"></div>
  <div id="grid"></div>
</main>
<script>
const $ = (id) => document.getElementById(id);
const esc = (s) => String(s ?? "").replace(/[&<>"']/g, (c) => ({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"}[c]));
const when = (t) => new Date(t * 1000).toLocaleString([], {dateStyle: "medium", timeStyle: "medium"});

async function loadSessions() {
  const list = await (await fetch("memory/sessions")).json();
  for (const s of list) {
    const o = document.createElement("option");
    o.value = s.session;
    o.textContent = `${s.session} · ${s.frames} frames`;
    $("session").appendChild(o);
  }
}

async function search(q) {
  const params = new URLSearchParams({ q: q ?? $("q").value, session: $("session").value, minutes: $("minutes").value, limit: 48 });
  $("status").textContent = "Searching…";
  const res = await (await fetch("memory/search?" + params)).json();
  const how = res.search === "meaning" ? "by meaning" : "by words (meaning model not loaded)";
  $("status").textContent = res.query
    ? `${res.results.length} frames for “${res.query}”, searched ${how}, in ${res.ms} ms`
    : `${res.results.length} latest frames (by time)`;
  $("grid").innerHTML = res.results.length ? res.results.map(card).join("")
    : res.query
      ? `<div class="empty">Nothing that looks like “${esc(res.query)}” was kept. Try other words, or another session or time.</div>`
      : `<div class="empty">No frame found. Use the phone app for a while, then search again.</div>`;
}

function card(f) {
  const pic = f.has_picture
    ? `<img src="memory/frame/${f.id}.jpg" alt="${esc(f.said)}" loading="lazy">`
    : `No picture (faces could not be checked)`;
  const chips = f.objects.map((o) => `<span class="chip ${o.hazard ? "danger" : ""}">${esc(o.name)}${o.position ? " · " + esc(o.position) : ""}${o.distance_m != null ? " · " + esc(o.distance_m) + " m" : ""}</span>`).join("");
  return `<article class="card">
    <div class="pic">${pic}</div>
    <div class="body">
      <div class="time"><span>${when(f.at)}</span>${f.score != null ? `<span class="score">match ${Math.round(f.score * 100)}%</span>` : ""}</div>
      <div class="said">${esc(f.said)}</div>
      ${f.read ? `<div class="read">Read: ${esc(f.read)}</div>` : ""}
      <div class="chips">${chips}</div>
    </div></article>`;
}

$("form").addEventListener("submit", (e) => { e.preventDefault(); search(); });
$("latest").addEventListener("click", () => { $("q").value = ""; search(""); });
document.querySelectorAll(".examples button").forEach((b) => b.addEventListener("click", () => { $("q").value = b.textContent; search(); }));
$("forget").addEventListener("click", async () => {
  const which = $("session").value;
  const label = which ? `all frames of session ${which}` : "ALL frames of ALL sessions";
  const box = $("status");
  box.innerHTML = `Delete ${esc(label)}? This cannot be undone. <button type="button" id="yes" class="light">Yes, delete</button>`;
  $("yes").addEventListener("click", async () => {
    const body = new FormData(); body.append("session", which);
    const res = await (await fetch("memory/forget", { method: "POST", body })).json();
    box.textContent = `${res.deleted} frames deleted.`;
    $("grid").innerHTML = "";
  });
});
loadSessions().then(() => search(""));
</script>
</body>
</html>"""
