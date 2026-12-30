/* The first page. The letters of the name are bodies, moved by the sentence below them. Without this script the name
   simply stands there. Films play while the pointer is over them. */
(() => {
"use strict";
const calm = matchMedia("(prefers-reduced-motion: reduce)").matches, V = Motion.v, TICK = 1 / 60;
const title = document.querySelector(".hero h1"), name = title.querySelector("span"), canvas = document.querySelector(".hero .letters"), pen = canvas.getContext("2d");
const area = document.querySelector(".hero textarea"), pre = document.querySelector(".hero pre"), fault = document.querySelector(".hero .fault");
const esc = s => s.replace(/[&<>]/g, c => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;" })[c]);
const book = new Motion.Book(WORDS);
let letters = [], waves = [], u = 90, base = 0, size = 100, wide = 0, high = 0, sharp = 1, seen = false, going = false, touched = false, now = 0, last = 0, rest = 0, next = 0.7, ink = [244, 246, 248], trail = "", ruler = [], hot = [];

// ─── the sentence ────────────────────────────────────────────────────────────────────────────────────────────────────
function coloured(text) {
  let s = "", at = 0;
  for (const m of [...book.marks].sort((a, b) => a.from - b.from)) { if (m.from < at) continue; const bad = book.errors.some(e => m.from < e.to && m.to > e.from); s += esc(text.slice(at, m.from)) + `<span class="w-${m.role}${bad ? " w-bad" : ""}">${esc(text.slice(m.from, m.to))}</span>`; at = m.to; }
  return s + (book.errors.length && text.slice(at).trim() ? `<span class="w-bad">${esc(text.slice(at))}</span>` : esc(text.slice(at))) + "\n";
}
function read() {
  const good = book.load(area.value);
  pre.innerHTML = coloured(area.value);
  fault.textContent = good ? "" : `${book.errors[0].what}. The last good sentence stays.`;
  if (good) for (const l of letters) { l.body.useBook(book); l.body.put("actor", [0, 0, 0]); l.body.settle(); }
  return good;
}
const heard = () => { const events = Object.keys(letters[0]?.body.listeners ?? {}).filter(e => e !== "land" && e !== "leave"); return events.includes("jump") || !events.length ? "jump" : events[0]; };

function colours() {
  const css = getComputedStyle(document.documentElement), of = name => { const h = css.getPropertyValue(name).trim(); return [1, 3, 5].map(i => parseInt(h.slice(i, i + 2), 16)); };
  ink = of("--ink"); hot = of("--trace"); ruler = of("--dim"); trail = css.getPropertyValue("--text").trim();
}

// ─── the letters ─────────────────────────────────────────────────────────────────────────────────────────────────────
function measure() {
  const hero = canvas.getBoundingClientRect(), text = name.firstChild, range = document.createRange();
  wide = hero.width; high = hero.height; sharp = Math.min(2, devicePixelRatio || 1);
  canvas.width = Math.round(wide * sharp); canvas.height = Math.round(high * sharp);
  size = parseFloat(getComputedStyle(name).fontSize); u = size * 0.62;
  pen.font = `700 ${size}px Unbounded`;
  const rise = pen.measureText("g").fontBoundingBoxAscent;
  [...text.data].forEach((c, i) => {
    range.setStart(text, i); range.setEnd(text, i + 1); const r = range.getBoundingClientRect();
    const l = letters[i] ??= { c, body: new Motion.Player(), past: [], busy: 0 };
    l.x = r.left - hero.left; l.w = r.width + size * 0.05; base = r.top - hero.top + rise;
  });
}
for (const [i, c] of [...name.textContent].entries()) {
  const body = new Motion.Player();
  body.put("actor", [0, 0, 0]);
  body.where = w => w[0] === "hit" ? letters[i].from ?? [1, 0, 0] : ["aim", "stick"].includes(w[0]) ? [1, 0, 0] : w[0] === "normal" ? [0, 1, 0] : null;
  letters.push({ c, body, past: [], busy: 0 });
}
function wave(x, alone) { // one event, heard later further away
  const event = heard();
  for (const l of letters) { const far = Math.abs(l.x + l.w / 2 - x) / u; if (!alone || far * u < l.w / 2) waves.push({ l, event, at: now + (alone ? 0 : far / 16), from: [Math.sign(l.x + l.w / 2 - x) || 1, 0, 0] }); }
  if (!alone) window.FIELD?.wave(x, base);
  wake();
}
const pose = l => ({ pos: l.body.value("actor.pos"), s: Math.max(0.05, l.body.value("actor.stretch")), turn: (l.body.value("actor.lean") + l.body.value("actor.spin")) * V.RAD, flash: l.body.value("actor.flash"), alpha: l.body.value("actor.alpha") });
const moved = (p, q) => !q || Math.hypot(...V.sub(p.pos, q.pos)) > 0.0004 || Math.abs(p.s - q.s) > 0.0004 || Math.abs(p.turn - q.turn) > 0.0004 || Math.abs(p.flash - q.flash) > 0.002;

function tick() {
  now += TICK;
  if (!touched && !calm && now >= next) { next = now + 5.2; wave(letters[Math.floor(Math.random() * letters.length)].x); }
  waves = waves.filter(w => { if (w.at > now) return true; const b = w.l.body; w.l.from = w.from; if (!b.moves("actor") && Math.hypot(...b.base["actor.pos"]) > 0.02) b.put("actor", [0, 0, 0]); b.send(w.event); w.l.busy = now + 0.4; return false; });
  for (const l of letters) {
    l.body.answer(); l.body.step(TICK / 2); l.body.step(TICK / 2);
    const before = l.now; l.now = pose(l); l.moves = moved(l.now, before);
    l.past = l.past.filter(p => now - p.t < 0.75);
    if (l.moves && Math.round(now * 60) % 4 === 0) l.past.push({ ...l.now, t: now });
  }
}
function put(l, p, draw) {
  const flat = Math.abs(Math.sin(p.turn)), mid = [l.x + l.w / 2 + p.pos[0] * u, base - p.pos[1] * u];
  pen.save(); pen.translate(mid[0], mid[1]); pen.rotate(p.turn); pen.scale(p.s, 1 / p.s); draw(-l.w / 2, flat); pen.restore();
}
function draw() {
  pen.setTransform(sharp, 0, 0, sharp, 0, 0); pen.clearRect(0, 0, wide, high);
  const y = base + size * 0.045, fade = pen.createLinearGradient(0, 0, wide, 0); // the ruler of the films, a line for every unit
  for (const [at, a] of [[0, 0], [0.12, 1], [0.88, 1], [1, 0]]) fade.addColorStop(at, `rgba(${ruler.join()},${a * 0.75})`);
  pen.strokeStyle = fade; pen.lineWidth = 1.5; pen.beginPath(); pen.moveTo(0, y); pen.lineTo(wide, y);
  for (let i = -40; i <= 40; i++) { const x = wide / 2 + i * u / 2; if (x > 0 && x < wide) { pen.moveTo(x, y); pen.lineTo(x, y + (i % 10 ? 7 : 15)); } }
  pen.stroke();
  pen.font = `700 ${size}px Unbounded`; pen.textBaseline = "alphabetic"; pen.lineJoin = "round";
  for (const l of letters) for (const p of l.past) { pen.globalAlpha = Math.max(0, 0.5 * (1 - (now - p.t) / 0.75)); pen.strokeStyle = trail; pen.lineWidth = 1; put(l, p, x => pen.strokeText(l.c, x, 0)); }
  pen.globalAlpha = 1;
  for (const l of letters) { const p = l.now ?? pose(l), f = Math.min(1, Math.max(0, p.flash)); pen.globalAlpha = Math.min(1, Math.max(0, p.alpha)); pen.fillStyle = `rgb(${ink.map((a, i) => Math.round(V.lerpf(a, hot[i], f))).join()})`; put(l, p, x => pen.fillText(l.c, x, 0)); }
  pen.globalAlpha = 1;
}
function frame(t) {
  rest += Math.min(0.1, last ? (t - last) / 1000 : TICK); last = t;
  while (rest >= TICK) { tick(); rest -= TICK; }
  draw();
  going = seen && !document.hidden && (waves.length > 0 || letters.some(l => l.moves || l.past.length || l.body.moves("actor")) || !touched && !calm);
  if (going) requestAnimationFrame(frame); else last = 0;
}
function wake() { if (!going && seen) { going = true; last = 0; requestAnimationFrame(frame); } }

Promise.race([document.fonts?.load("700 100px Unbounded", "gogomotion") ?? Promise.resolve(), new Promise(r => setTimeout(r, 2500))]).then(() => {
  measure(); colours(); read(); draw(); title.classList.add("alive"); window.FIELD?.stand(base + size * 0.045);
  document.addEventListener("theme", () => { colours(); draw(); });
  new ResizeObserver(() => { measure(); draw(); window.FIELD?.stand(base + size * 0.045); }).observe(canvas);
  new IntersectionObserver(([e]) => { seen = e.isIntersecting; wake(); }).observe(canvas);
  document.addEventListener("visibilitychange", wake);
  const x = e => e.clientX - canvas.getBoundingClientRect().left, on = e => { const y = e.clientY - canvas.getBoundingClientRect().top; return Math.abs(y - base + size * 0.3) < size * 0.6; };
  canvas.onpointerdown = e => { touched = true; wave(x(e)); };
  let over = null;
  canvas.onpointermove = e => { if (calm || e.pointerType === "touch") return; const at = x(e), l = on(e) ? letters.find(l => at > l.x && at < l.x + l.w) : null; if (l && l !== over && l.busy < now && !l.body.moves("actor")) { touched = true; wave(at, true); } over = l; };
  area.oninput = () => { touched = true; if (read()) { waves = []; wave(letters[0].x); } };
});

// ─── films ───────────────────────────────────────────────────────────────────────────────────────────────────────────
for (const a of document.querySelectorAll(".prints a")) {
  const film = a.querySelector("video"); if (!film) continue;
  const go = () => { const of = THEME.of(film.dataset.src); if (film.dataset.of !== of) { film.preload = "auto"; film.src = film.dataset.of = of; } film.onplaying = () => film.classList.add("on"); film.play().catch(() => {}); }, stop = () => { film.pause(); film.classList.remove("on"); };
  a.addEventListener("pointerenter", e => { if (e.pointerType !== "touch") go(); }); a.addEventListener("pointerleave", stop); a.addEventListener("focus", go); a.addEventListener("blur", stop);
}
for (const film of document.querySelectorAll(".wave video")) {
  let near = false; const show = () => { film.poster = THEME.of(film.dataset.poster); const of = THEME.of(film.dataset.src); if (!near || calm) { film.pause(); return; } if (film.dataset.of !== of) { const t = film.currentTime; film.preload = "auto"; film.src = film.dataset.of = of; film.onloadedmetadata = () => { film.currentTime = t; }; } film.play().catch(() => {}); };
  show(); new IntersectionObserver(([e]) => { near = e.isIntersecting; show(); }, { rootMargin: "200px" }).observe(film); document.addEventListener("theme", show);
}
window.HELLO = { letters, wave, get book() { return book; } };
})();
