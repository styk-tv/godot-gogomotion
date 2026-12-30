/* The plates of the catalog. Each has a film from Godot, the same scene worked out here by motion.js, charts of what is
   going on, and the sentence that causes it. Change the sentence and the scene plays again. Nothing runs that is not on the screen. */
(() => {
"use strict";
const M = Motion, V = M.v, { words, entries } = CATALOG, { add, sub, mul, dot, len, lerp, lerpf, clamp } = V;
const TICK = 1 / 60, calm = matchMedia("(prefers-reduced-motion: reduce)").matches;
// The colours of a scene: the letters and arrows are those of the page, the bodies those of the films (pages/record.gd).
let INK, TEXT, DIM, WHEN, WHAT, CURVE, ONLY, GROUND, LINE, GREY, TENSION, HOT, BODY;
const rgb = hex => [1, 3, 5].map(i => parseInt(hex.slice(i, i + 2), 16));
function paint() {
  const css = getComputedStyle(document.documentElement);
  [INK, TEXT, DIM, WHEN, WHAT, CURVE, ONLY, GROUND] = ["ink", "text", "dim", "when", "what", "trace", "only", "ground"].map(n => css.getPropertyValue("--" + n).trim());
  [GREY, LINE, HOT] = THEME.light ? ["#4A5158", "#6F7880", "#DD6200"] : ["#C9CDD2", "#8A9199", "#FF8A1F"];
  TENSION = rgb(HOT); BODY = rgb(GREY).map(c => (c /= 255) <= 0.04045 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4);
}
paint();
const el = (tag, props = {}, ...kids) => { const e = Object.assign(document.createElement(tag), props); e.append(...kids); return e; };
const esc = s => String(s).replace(/[&<>"]/g, c => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" })[c]);
const short = x => { if (x === null || x === undefined || !isFinite(x)) return "–"; const a = Math.abs(+x.toFixed(2)), s = (Math.round(x * 1000) / 1000).toFixed(a >= 100 ? 0 : a >= 10 ? 1 : 2); return s.replace(/^-(0(\.0+)?)$/, "$1").replace("-", "−"); };
let speed = 1;

// ─── what a chart can ask of a moment ────────────────────────────────────────────────────────────────────────────────
const VIEW = { w: 1120, h: 560 };
function project(p, eye) { // to points of a picture 1120 × 560
  const d = sub(p, eye.at), z = -dot(d, eye.basis[2]), f = VIEW.h / 2 / Math.tan(eye.fov / 2);
  return z < 0.05 ? null : [VIEW.w / 2 + f * dot(d, eye.basis[0]) / z, VIEW.h / 2 - f * dot(d, eye.basis[1]) / z, z, f / z];
}
// charts that come when a slider moves something the others do not show
const ALSO = [{ k: ["speed"], t: "Speed", u: "u/s" }, { k: ["pos.x"], t: "Place", u: "u" }, { k: ["pos.y"], t: "Height of the feet", u: "u" }, { k: ["actor.lean"], t: "Lean", u: "°" }, { k: ["actor.spin"], t: "Spin", u: "°" }, { k: ["actor.stretch"], t: "Length", u: "u" }, { k: ["actor.flash"], t: "Flash", u: "" }];
const newest = (run, q, thing) => { let e = null; for (const x of run.thrown) if (x.thing === thing && x.born <= q.life + 1e-6 && q.life < Math.min(x.gone, x.born + x.life)) e = x; return e; };
function reader(key, run) {
  if (key.startsWith("range:")) { const [, lo, hi, name] = key.split(":"); return q => { const x = q.signals[name] ?? 0; return x < 0 ? -lo * x : hi * x; }; } // a signal that points both ways
  const m = /^(-?[\d.]+)([*/])(.+?)([+-][\d.]+)?$/.exec(key);
  if (m) { const f = reader(m[3], run), k = +m[1], more = +(m[4] ?? 0); return q => { const x = f(q); return x === null ? null : (m[2] === "*" ? k * x : k / x) + more; }; }
  const [a, b, c] = key.split("."), axis = { x: 0, y: 1, z: 2 };
  const spot = () => add(sub(run.spec.target, mul(run.spec.aim, 0.855)), [0, 0.6, 0]);
  switch (a) {
    case "pos": case "vel": return q => q[a][axis[b]];
    case "speed": return q => len(q.vel);
    case "mid": return q => q.pose.at[1];
    case "fov": return q => q.eye.fov / V.RAD;
    case "signal": return q => q.signals[b] ?? 0;
    case "pull": return q => (q.signals.stick ?? 0) * q.aim[axis[b]];
    case "screen": { const p = spot(); return q => 100 * project(p, q.eye)[0] / VIEW.w; }
    case "plain": { const x = 100 * project(spot(), run.samples[0].eye)[0] / VIEW.w; return q => 50 + (x - 50) * q.values["cam.zoom"]; }
    case "ring": return q => { const e = newest(run, q, "ring"); return e ? lerpf(e.size[0], e.size.at(-1), M.share(e.kernel, q.life - e.born, e.a, e.b)) : null; };
    case "size": return q => { const e = newest(run, q, b); return e?.size?.length > 1 ? lerpf(e.size[0], e.size.at(-1), M.share(e.kernel, q.life - e.born, e.a, e.b)) : null; };
    case "count": return q => run.thrown.reduce((n, e) => n + (e.thing === b && e.born <= q.life + 1e-6 && q.life < Math.min(e.gone, e.born + e.life) ? e.count ?? 1 : 0), 0);
    case "age": return q => { const e = newest(run, q, "dust"); return e ? q.life - e.born : null; };
    case "debris": return q => { const e = newest(run, q, "debris"); if (!e) return null; const t = q.life - e.born; return Math.max(0, 5 * t - e.a * t * t / 2); };
  }
  return c ? q => q.values[a + "." + b][axis[c]] : q => q.values[key];
}
const wanted = plots => [...new Set(["cam.zoom", "target.pos.x", "target.stretch", ...[...ALSO, ...plots].flatMap(p => p.k)].map(k => k.replace(/^-?[\d.]+[*/]/, "").replace(/[+-][\d.]+$/, "")).filter(k => /^(actor|cam|world|target)\./.test(k)).map(k => k.split(".").slice(0, 2).join(".")))];

function moment(run, t) { // between two samples
  const S = run.samples, x = clamp(t * 120, 0, S.length - 1), i = Math.min(S.length - 2, Math.floor(x)), f = x - i, a = S[i], b = S[i + 1];
  const mixB = (p, q) => p.map((c, n) => lerp(c, q[n], f));
  return { ...a, t, life: lerpf(a.life, b.life, f), pos: lerp(a.pos, b.pos, f), vel: lerp(a.vel, b.vel, f), pose: { basis: mixB(a.pose.basis, b.pose.basis), at: lerp(a.pose.at, b.pose.at, f) },
    eye: { basis: mixB(a.eye.basis, b.eye.basis), at: lerp(a.eye.at, b.eye.at, f), fov: lerpf(a.eye.fov, b.eye.fov, f) }, target: a.target && { ...a.target, at: lerp(a.target.at, b.target.at, f), stretch: lerpf(a.target.stretch, b.target.stretch, f) } };
}

// ─── drawing ─────────────────────────────────────────────────────────────────────────────────────────────────────────
const CUBE = [[[1, 0, 0], [0, 1, 0], [0, 0, 1]], [[0, 1, 0], [0, 0, 1], [1, 0, 0]], [[0, 0, 1], [1, 0, 0], [0, 1, 0]]].flatMap(([n, u, w]) => [1, -1].map(s => ({ n: mul(n, s), at: [[-1, -1], [1, -1], [1, 1], [-1, 1]].map(([a, b]) => add(mul(n, s * 0.5), add(mul(u, a * 0.5), mul(w, b * 0.5)))) })));
const SUN = V.norm([0.289, 0.788, 0.544]), tone = x => Math.round(255 * (x <= 0.0031308 ? 12.92 * x : 1.055 * x ** (1 / 2.4) - 0.055));
const shade = (n, flash = 0) => { const l = 0.26 + 1.05 * Math.max(0, dot(n, SUN)); return BODY.map((c, i) => Math.round(lerpf(tone(Math.min(1, c * l)), TENSION[i], clamp(flash, 0, 1)))); };
const chance = seed => { let s = seed * 7919 + 13; return () => (s = (s * 16807) % 2147483647) / 2147483647; };

class Pen {
  constructor(ctx, eye) { this.c = ctx; this.eye = eye; this.taken = []; }
  at(p) { return project(p, this.eye); }
  path(points, close) { let on = false; this.c.beginPath(); for (const p of points) { const q = this.at(p); if (!q) { on = false; continue; } on ? this.c.lineTo(q[0], q[1]) : this.c.moveTo(q[0], q[1]); on = true; } if (close) this.c.closePath(); }
  line(points, colour, wide = 1.5, alpha = 1, close = false) { const c = this.c; c.globalAlpha = alpha; c.strokeStyle = colour; c.lineWidth = wide; this.path(points, close); c.stroke(); c.globalAlpha = 1; }
  cube(pose, { flash = 0, alpha = 1, stroke } = {}) {
    for (const f of CUBE) {
      const n = V.norm(V.apply(pose.basis, f.n)), pts = f.at.map(p => add(pose.at, V.apply(pose.basis, p)));
      if (dot(n, sub(this.eye.at, pts[0])) <= 0) continue;
      this.c.globalAlpha = alpha; this.path(pts, true);
      if (stroke) { this.c.strokeStyle = stroke; this.c.lineWidth = 1.2; this.c.stroke(); } else { this.c.fillStyle = `rgb(${shade(n, flash)})`; this.c.fill(); }
      this.c.globalAlpha = 1;
    }
  }
  frame(b, colour = LINE, wide = 1.7) {
    const corner = (x, y, z) => add(b.at, add(add(mul(b.axes[0], x * b.half[0]), mul(b.axes[1], y * b.half[1])), mul(b.axes[2], z * b.half[2])));
    for (const s of [-1, 1]) this.line([[-1, -1], [1, -1], [1, 1], [-1, 1]].map(([x, y]) => corner(x, y, s)), colour, wide, 1, true);
    for (const [x, y] of [[-1, -1], [1, -1], [1, 1], [-1, 1]]) this.line([corner(x, y, -1), corner(x, y, 1)], colour, wide);
  }
  circle(at, r, colour, alpha, wide) { const q = this.at(at); if (!q || r <= 0) return; const c = this.c; c.globalAlpha = alpha; c.strokeStyle = colour; c.lineWidth = Math.max(1, wide * q[3]); c.beginPath(); c.arc(q[0], q[1], r * q[3], 0, 7); c.stroke(); c.globalAlpha = 1; }
  arrow(from, way, colour, name, beside) {
    const a = this.at(from), b = this.at(add(from, way)); if (!a || !b) return;
    const d = Math.hypot(b[0] - a[0], b[1] - a[1]); if (d < 9) return;
    const u = [(b[0] - a[0]) / d, (b[1] - a[1]) / d], c = this.c; c.strokeStyle = c.fillStyle = colour; c.lineWidth = 2.2;
    c.beginPath(); c.moveTo(a[0], a[1]); c.lineTo(b[0] - u[0] * 8, b[1] - u[1] * 8); c.stroke();
    c.beginPath(); c.moveTo(b[0], b[1]); c.lineTo(b[0] - u[0] * 11 - u[1] * 5, b[1] - u[1] * 11 + u[0] * 5); c.lineTo(b[0] - u[0] * 11 + u[1] * 5, b[1] - u[1] * 11 - u[0] * 5); c.fill();
    if (beside) this.say(b[0] + (beside === "far" ? -11 : 11), b[1] + 4, name, INK, beside === "far" ? "right" : "left", 15, true);
    else this.say(b[0] + u[0] * 12, b[1] + u[1] * 14 + (Math.abs(u[0]) > 0.5 ? 5 : u[1] > 0 ? 12 : 0), name, INK, Math.abs(u[0]) > 0.5 ? (u[0] > 0 ? "left" : "right") : "center", 15, true);
  }
  say(x, y, text, colour = TEXT, align = "left", size = 15, free = false) { // free: takes another line where a text stands already
    const c = this.c; c.font = `500 ${size * this.big}px Archivo, sans-serif`; c.textAlign = align; c.lineWidth = 4; c.strokeStyle = GROUND;
    const w = c.measureText(text).width, l = align === "right" ? x - w : align === "center" ? x - w / 2 : x, high = size * this.big, at = n => clamp(y + n * high * 1.3, 17, VIEW.h - 10);
    const hit = n => this.taken.some(o => o.l < l + w + 4 && o.l + o.w > l - 4 && Math.abs(o.y - at(n)) < high); y = at(free ? [0, -1, 1, -2, 2].find(n => !hit(n)) ?? 0 : 0);
    this.taken.push({ l, w, y }); c.strokeText(text, x, y); c.fillStyle = colour; c.fillText(text, x, y);
  }
}

function drawWorld(pen, run, q) {
  const { spec } = run, floors = run.boxes.filter((b, i) => spec.boxes[i].floor), solids = run.boxes.filter((b, i) => !spec.boxes[i].floor);
  if (spec.motion.pitch > 30) {
    for (let x = -14; x <= 14; x++) pen.line([[x, -0.02, -7], [x, -0.02, 7]], LINE, 1, x % 5 ? 0.16 : 0.42);
    for (let z = -7; z <= 7; z++) pen.line([[-14, -0.02, z], [14, -0.02, z]], LINE, 1, z % 5 ? 0.16 : 0.42);
  } else for (const b of floors) {
    const lo = b.at[0] - b.half[0], hi = b.at[0] + b.half[0], top = b.at[1] + b.half[1] - 0.02;
    for (const z of [-0.8, 0.8]) pen.line(Array.from({ length: 9 }, (_, i) => [lerpf(Math.max(lo, -40), Math.min(hi, 40), i / 8), top, z]), LINE, 1.6, 0.8);
    for (const x of [lo, hi]) if (Math.abs(x) < 39) pen.line([[x, top, -0.8], [x, top, 0.8]], LINE, 1.6, 0.8);
    for (let x = Math.ceil(Math.max(lo, -40)); x <= Math.min(hi, 40); x++) pen.line([[x, top, 0.8], [x, top, x % 5 ? 1.02 : 1.3]], LINE, 1.4, 0.8);
  }
  for (const b of solids) pen.frame(b);
  for (const m of spec.marks ?? []) { const p = pen.at(spec.places[m]); if (p) { pen.c.fillStyle = LINE; pen.c.beginPath(); pen.c.arc(p[0], p[1], 0.11 * p[3], 0, 7); pen.c.fill(); } }
  if (q.target) { const s = q.target.stretch; pen.line(Array.from({ length: 49 }, (_, i) => add(q.target.at, [Math.cos(i * Math.PI / 24) * 0.8 * s, 0.6 + Math.sin(i * Math.PI / 24) * 0.8 * s ** -0.72, 0])), HOT, 4.5); }
}

function drawThings(pen, run, q) {
  const face = q.eye.basis, c = pen.c, orange = HOT, grey = GREY, dust = rgb(GREY).join();
  for (const e of run.thrown) {
    const age = q.life - e.born;
    if (age < 0 || age >= e.life || q.life > e.gone) continue;
    const k = M.share(e.kernel, age, e.a, e.b), gone = clamp(age / e.life, 0, 1), lo = e.size[0] ?? 0.3, hi = e.size.at(-1) ?? 1.2, r = chance(e.dice), dot2 = (p, wide, colour, alpha) => { const s = pen.at(p); if (!s) return; c.globalAlpha = alpha; c.fillStyle = colour; const w = Math.max(1.5, wide * s[3]); c.fillRect(s[0] - w / 2, s[1] - w / 2, w, w); c.globalAlpha = 1; };
    if (e.thing === "ring") pen.circle(add(e.at, [0, e.at[1] > 0.3 ? 0 : 0.5, 0]), lerpf(lo, hi, k), orange, 1 - gone, 0.09);
    else if (e.thing === "shock") pen.line(Array.from({ length: 41 }, (_, i) => add(e.at, [Math.cos(i * Math.PI / 20) * lerpf(lo, hi, k), 0.03, Math.sin(i * Math.PI / 20) * lerpf(lo, hi, k)])), orange, 3, 1 - gone);
    else if (e.thing === "shard" || e.thing === "spark") for (let i = 0; i < e.count; i++) {
      const a = e.count > 1 ? 2 * Math.PI * (i + r() * 0.5) / e.count : 0.4 + 2.3 * r(), way = add(mul(face[0], Math.cos(a)), mul(face[1], Math.sin(a))), far = e.thing === "shard" ? lerpf(lo, hi, k) * lerpf(0.7, 1, r()) : gone * 0.9 + 0.25, long = (0.4 * (1 - gone) + 0.05) * lerpf(0.5, 1, r());
      pen.line([add(e.at, mul(way, far - long)), add(e.at, mul(way, far + long))], orange, 3.4, 1 - gone * gone);
    } else if (e.thing === "dust") for (let i = 0; i < e.count; i++) {
      const fast = Math.hypot(e.vel[0], e.vel[2]), back = fast > 3 ? mul(e.vel, -1 / fast) : null, out = back ? add(mul(back, lerpf(0.1, 1, r())), [0, lerpf(-0.12, 0.3, r()), lerpf(-0.3, 0.3, r())]) : [(i % 2 ? 1 : -1) * lerpf(0.5, 1, r()), 0, lerpf(-0.6, 0.6, r())], lift = lerpf(0.15, 1, r());
      const s = pen.at(add(add(e.at, mul(out, 0.1 + k)), [0, 0.14 + lift * k, 0])), w = lerpf(0.3, 1.2, k) * lerpf(0.65, 1.3, r()) * 0.5;
      if (s) { const g = c.createRadialGradient(s[0], s[1], 0, s[0], s[1], w * s[3]); g.addColorStop(0, `rgba(${dust},.55)`); g.addColorStop(0.55, `rgba(${dust},.22)`); g.addColorStop(1, `rgba(${dust},0)`); c.globalAlpha = (1 - gone) * 0.8; c.fillStyle = g; c.beginPath(); c.arc(s[0], s[1], w * s[3], 0, 7); c.fill(); c.globalAlpha = 1; }
      dot2(add(add(e.at, mul(out, 0.2 + 1.3 * k)), [0, 0.1 + (lift + 0.3) * k, 0]), 0.06, grey, 1 - gone);
    } else if (e.thing === "pip") for (let i = 0; i < e.count; i++) dot2(add(e.at, [lerpf(-0.7, 0.7, r()) * k, 0.06 + r() * 0.5 * k, lerpf(-0.4, 0.4, r())]), lerpf(0.06, 0.12, r()), grey, 1 - gone * gone);
    else if (e.thing === "debris") for (let i = 0; i < e.count; i++) { const up = lerpf(2, 6.5, r()); dot2(add(e.at, [lerpf(-4, 4, r()) * age, 0.05 + Math.max(0, up * age - e.a * age * age / 2), 0.3 + lerpf(-1, 1, r()) * age]), lerpf(0.05, 0.13, r()), grey, 1 - gone * gone); }
    else if (e.thing === "ghost") pen.cube({ basis: V.scaled(V.heading(e.vel), [e.stretch, 1 / e.stretch, 0.9]), at: add(e.at, [0, 0.5, -0.05]) }, { alpha: 0.8 * k });
  }
}

/** Over the film and over the live picture alike: exposures at equal times, the path, and the arrows. */
function drawMarks(pen, run, q, all) {
  const S = run.samples, moved = S.some(s => len(sub(s.pose.at, S[0].pose.at)) > 0.4), follows = S.some(s => len(sub(s.eye.at, S[0].eye.at)) > 0.05);
  if (run.spec.rope && q.kind === "round") pen.line([run.spec.places[run.spec.rope], add(q.pos, [0, 0.5, 0])], TEXT, 1.6);
  if (run.spec.room) { const { at, size } = run.spec.places[run.spec.room], y = 0.02; pen.c.setLineDash([7, 6]); pen.line([[at[0], y, -0.8], [at[0] + size[0], y, -0.8], [at[0] + size[0], y, 0.8], [at[0], y, 0.8]], ONLY, 2, 1, true); pen.c.setLineDash([]); }
  if (moved) {
    const past = S.filter(s => s.t <= q.t).map(s => s.pose.at), next = S.filter(s => s.t >= q.t).map(s => s.pose.at);
    pen.line([...past, q.pose.at], CURVE, 2, 0.95);
    if (all) { pen.c.setLineDash([2, 6]); pen.line([q.pose.at, ...next], CURVE, 1.6, 0.6); pen.c.setLineDash([]); }
    if (!follows || all) for (let i = 0; i < S.length; i += 10) if (all ? Math.abs(S[i].t - q.t) > 0.02 : S[i].t < q.t - 0.02) pen.cube(S[i].pose, { stroke: TEXT, alpha: all ? 0.55 : clamp(0.62 - (q.t - S[i].t) * 0.5, 0.13, 0.6) });
  }
  // what happens is named where it happened; names of the same moment stand below each other, a touch behind its wall
  const names = [], c = pen.c; c.font = `500 ${17 * pen.big}px Archivo, sans-serif`;
  for (const e of run.events) if (names.length < 12 && Math.abs(q.t - e.t) < 0.8 && e.event !== "swing") {
    const n = e.event === "touch" ? run.samples.find(s => s.t >= e.t - 1e-6 && s.t < e.t + 0.1 && len(s.wall))?.wall ?? [0, 0, 0] : [0, 0, 0], body = pen.at(add(e.at, [0, 0.5, 0])), wall = len(n) && body ? pen.at(add(e.at, add([0, 0.5, 0], mul(n, -1.15)))) : null, foot = pen.at(add(e.at, [0, -0.32, 0.8])), p = wall ?? foot; if (!p) continue;
    const under = !wall && q.gravity > 0 && Math.abs(q.pos[0] - e.at[0]) < 1.2, flat = wall && Math.abs(wall[0] - body[0]) > Math.abs(wall[1] - body[1]), text = e.event + (e.detail && e.detail !== e.event ? `(${e.detail})` : ""), w = c.measureText(text).width, align = under ? "right" : flat ? wall[0] > body[0] ? "left" : "right" : "center";
    let x = p[0] - (under ? 0.72 * p[3] : 0), l = align === "right" ? x - w : align === "left" ? x : x - w / 2; const in_ = clamp(l, 6, VIEW.w - w - 6) - l; x += in_; l += in_;
    const step = 22 * pen.big; let y = p[1] + (wall ? 5 : 22), way = y + 2 * step > VIEW.h ? -1 : 1; y = Math.min(VIEW.h - 12, y);
    for (let i = 0; i < 6 && names.some(o => Math.abs(o.y - y) < step - 1 && Math.abs(o.t - e.t) < 0.4 && o.l < l + w + 8 && o.l + o.w > l - 8); i++) y += way * step;
    names.push({ t: e.t, l, w, y }); if (q.t < e.t || q.t >= e.t + 0.4) continue;
    c.globalAlpha = clamp((e.t + 0.4 - q.t) * 6, 0, 1); pen.say(x, y, text, WHEN, align, 17); c.globalAlpha = 1; c.font = `500 ${17 * pen.big}px Archivo, sans-serif`;
  }
  const mid = q.pose.at;
  const v = len(q.vel), from = pen.at(mid), to = pen.at(add(mid, mul(q.vel, 0.02))), ahead = from && to && to[0] - from[0] > 0.5; // the arrows begin where the body ends; gravity is written behind the body, the speed before it
  if (q.gravity > 0) pen.arrow(add(mid, [0, -0.6, 0]), [0, -clamp(q.gravity * 0.016, 0.4, 1.5), 0], DIM, short(q.gravity) + " u/s²", ahead ? "far" : true);
  if (v > 0.4) pen.arrow(add(mid, mul(q.vel, 0.6 / v)), mul(q.vel, Math.min(0.07, 2.2 / v)), WHAT, short(v) + " u/s", q.gravity > 0 && q.vel[1] < -0.6 * v ? (ahead ? true : "far") : false);
  if (len(q.wall)) pen.arrow(add(mid, mul(q.wall, 0.6)), mul(q.wall, 0.8), ONLY, "normal");
}

// ─── charts ──────────────────────────────────────────────────────────────────────────────────────────────────────────
function ticksOf(lo, hi, n = 3) { const t = ticksAt(lo, hi, n); return t.length > 1 || n > 5 ? t : ticksOf(lo, hi, n + 1); }
function ticksAt(lo, hi, n) { const raw = (hi - lo) / n || 1, p = 10 ** Math.floor(Math.log10(raw)), s = [1, 2, 2.5, 5, 10].find(m => m * p >= raw) * p, out = []; for (let x = Math.ceil(lo / s - 1e-9) * s; x <= hi + s * 1e-6; x += s) out.push(Math.abs(x) < 1e-9 ? 0 : x); return out; }
const label = x => String(Math.round(x * 1000) / 1000).replace("-", "−");
const beside = (S, row, a, b, X, Y) => { // on the side of the straight line where the curve is not
  let best = [-1, 0]; for (const f of [0.3, 0.72]) { const i = Math.round(lerpf(a, b, f)), off = row[i] - lerpf(row[0], row[b], f); if (Math.abs(off) > best[0]) best = [Math.abs(off), f, off]; }
  const [, f, off] = best, over = (off < 0) === (row[b] > row[0]), x = X(S[Math.round(lerpf(a, b, f))].t), y = Y(lerpf(row[0], row[b], f));
  return over ? `<text x="${x - 9}" y="${y - 8}" text-anchor="end">even speed</text>` : `<text x="${x + 9}" y="${y + 17}">even speed</text>`;
};
const plain = s => s.replace(/<[^>]+>|&[a-z]+;/g, "");
const apart = (rows, S, X, Y, x0, x1, y) => { let d = 99; for (const r of rows) for (let i = 0; i < S.length; i += 2) { const x = X(S[i].t); if (x > x0 - 4 && x < x1 + 4 && r[i] !== null) d = Math.min(d, Math.abs(Y(r[i]) - y)); } return Math.min(d, 14); };
const PAD = { l: 42, r: 14, t: 16, b: 6 };

const LOW = () => innerHeight < 820; // little room: film, charts and sliders should still be seen together
function chart(run, plot, last, rec, first, was) { // was: the scene as it was before something changed
  const get = plot.k.map(k => reader(k, run)), S = run.samples, W = Math.max(300, chart.wide), H = (plot.k.length > 1 || last ? 128 : 116) - (LOW() ? 18 : 0), bottom = last ? 24 : 6, h = H - PAD.t - bottom;
  const real = x => Number.isFinite(x) ? x : null, rows = get.map(g => S.map(q => real(g(q)))), old = was ? was.plot.k.map(k => was.run.samples.map(reader(k, was.run)).map(real)) : [], flat = [...rows, ...old].flat().filter(x => x !== null), refs = (plot.lines ?? []).map(l => l.y);
  if (!flat.length) flat.push(0);
  let lo = Math.min(...flat, ...refs), hi = Math.max(...flat, ...refs);
  if (hi - lo < 1e-6) { lo -= 0.5; hi += 0.5; }
  const air = (hi - lo) * 0.07; lo -= air; hi += air;
  const X = t => PAD.l + (W - PAD.l - PAD.r) * t / run.seconds, Y = y => PAD.t + h * (1 - (y - lo) / (hi - lo));
  let tags = "";
  const trace = row => { let d = "", on = false; row.forEach((y, i) => { if (y === null) { on = false; return; } if (on && plot.step && row[i - 1] !== y) d += `H${X(S[i].t).toFixed(1)}`; d += `${on ? "L" : "M"}${X(S[i].t).toFixed(1)} ${Y(y).toFixed(1)}`; on = true; }); return d; };
  let s = `<svg height="${H}" viewBox="0 0 ${W} ${H}" role="img" aria-label="${esc(plot.t)} over time">`;
  const taken = [], keep = (x0, x1, y) => { taken.push([x0, x1, y]); }, free = (x0, x1, y) => taken.some(([a, b, z]) => x0 < b + 4 && x1 > a - 4 && Math.abs(y - z) < 13) ? -99 : 0; // no label on another
  const near = (x0, x1, y) => Math.min(apart(rows, S, X, Y, x0, x1, y), ...(plot.lines ?? []).map(l => Math.abs(Y(l.y) - y))); // how close a line comes to a label
  const wide = text => plain(text).length * 6.1, best = list => list.reduce((a, b) => b.d > a.d + 3 ? b : a, list[0] ?? { x: PAD.l + 6, y: PAD.t + 12, d: 0 });
  for (const x of run.spec.pressed ?? []) { const w = wide("pressed"), a = X(x) - 6 - w, y = PAD.t + h - 6; keep(a, a + w, y); tags += `<text x="${a}" y="${y}">pressed</text>`; }
  const own = [...new Set((run.spec.acts ?? []).filter(a => a[1] === "state").map(a => a[2]))].map(n => [n, q => q.on.includes(n)]);
  for (const [name, test] of [["air", q => q.up], ["wall", q => len(q.wall) > 0], ["freeze", q => q.pace === 0], ...own]) // states are bands
    for (let i = 0; i < S.length; i++) if (test(S[i]) && !(i && test(S[i - 1]))) { let j = i; while (j + 1 < S.length && test(S[j + 1])) j++; const a = X(S[Math.max(0, i - 1)].t), b = X(S[j].t); if (b - a > 3) s += `<rect x="${a}" y="${PAD.t}" width="${b - a}" height="${h}" fill="var(--only)" opacity="${name === "wall" || name === "freeze" ? 0.24 : 0.11}"/>`; if (b - a > wide(name) + 10) { const w = wide(name), at = best([[b - 5 - w, PAD.t + h - 6], [a + 5, PAD.t + h - 6], [b - 5 - w, PAD.t + 13], [a + 5, PAD.t + 13], [(a + b - w) / 2, PAD.t + h - 6], [(a + b - w) / 2, PAD.t + h / 2]].map(([x, y]) => ({ x, y, d: near(x, x + w, y - 4) + free(x, x + w, y) }))); keep(at.x, at.x + w, at.y); tags += `<text x="${at.x}" y="${at.y}">${name}</text>`; } }
  s += tags;
  for (const y of ticksOf(lo, hi)) s += `<path d="M${PAD.l} ${Y(y)}H${W - PAD.r}" stroke="var(--edge)"/><text x="${PAD.l - 8}" y="${Y(y) + 4}" text-anchor="end">${label(y)}</text>`;
  let end = 0, before = -9;
  for (const e of [...run.events].sort((a, b) => a.t - b.t)) { // each name as near to its line as the one before it allows
    const x = X(e.t), w = wide(e.event); if (x - before < 2) continue; before = x;
    s += `<path d="M${x} ${PAD.t - 3}V${PAD.t + h}" stroke="var(--when)" opacity=".55"/>`;
    const at = Math.min(Math.max(x - w / 2, end + 8), W - w); if (at > x + 3) continue;
    s += `<text x="${at}" y="${PAD.t - 6}">${esc(e.event)}</text>`; end = at + w; keep(at, at + w, PAD.t - 6);
  }
  for (const x of run.spec.pressed ?? []) s += `<path d="M${X(x)} ${PAD.t - 3}V${PAD.t + h}" stroke="var(--when)" stroke-dasharray="2 3"/>`;
  for (const l of plot.lines ?? []) s += `<g class="ref"><path d="M${PAD.l} ${Y(l.y)}H${W - PAD.r}" stroke="var(--dim)" stroke-dasharray="5 4" stroke-width="1.2"/>${l.t ? (w => { const at = best([[W - PAD.r - w, -5], [W - PAD.r - w, 14], [PAD.l + 6, -5], [PAD.l + 6, 14], [(W - w) / 2, -5]].filter(([, o]) => Y(l.y) + o < PAD.t + h + 2 && Y(l.y) + o > PAD.t - 9).map(([x, o]) => ({ x, y: Y(l.y) + o, d: apart(rows, S, X, Y, x, x + w, Y(l.y) + o - 4) + free(x, x + w, Y(l.y) + o) }))); keep(at.x, at.x + w, at.y); return `<text x="${at.x}" y="${at.y}">${l.t.replace("τ", '<tspan class="var">τ</tspan>')}</text>`; })(wide(l.t)) : ""}</g>`;
  if (plot.even) { const a = S.findIndex((q, i) => i && rows[0][i] !== rows[0][0]), b = rows[0].findLastIndex((y, i) => i && Math.abs(y - rows[0][i - 1]) > 1e-5); if (a > 0) s += `<g class="ref"><path d="M${X(S[a - 1].t)} ${Y(rows[0][0])}L${X(S[b].t)} ${Y(rows[0][b])}" stroke="var(--dim)" stroke-dasharray="5 4" stroke-width="1.2"/>${beside(S, rows[0], a, b, X, Y)}</g>`; }
  const colours = ["var(--trace)", "var(--what)"];
  for (const row of old) { let d = "", on = false; row.forEach((y, i) => { if (y === null) { on = false; return; } const x = X(was.run.samples[i].t).toFixed(1); if (on && plot.step && row[i - 1] !== y) d += `H${x}`; d += `${on ? "L" : "M"}${x} ${Y(y).toFixed(1)}`; on = true; }); s += `<path class="was" d="${d}" fill="none" stroke="var(--line)" stroke-width="1.5" stroke-linejoin="round"/>`; }
  rows.map((r, i) => [r, i]).reverse().forEach(([r, i]) => { s += `<path d="${trace(r)}" fill="none" stroke="${colours[i]}" stroke-width="2" stroke-linejoin="round"/>`; });
  if (plot.births) for (const e of run.thrown) if (e.thing === plot.births) s += `<circle cx="${X(e.born)}" cy="${Y(e.at[0])}" r="4" fill="var(--ground)" stroke="var(--ink)" stroke-width="1.6"/>`;
  if (rec) plot.k.forEach((k, i) => (rec[k] ?? []).forEach((y, n) => { if (n % 4 === 0 && y !== null) s += `<circle cx="${X(n * TICK)}" cy="${Y(y)}" r="1.9" fill="var(--ink)"/>`; }));
  if (last) for (const t of ticksOf(0, run.seconds, 6)) s += `<text x="${X(t)}" y="${H - 5}" text-anchor="${t ? "middle" : "start"}">${Math.round(t * 1000)}${t ? "" : " ms"}</text>`;
  s += `<g class="now"><path stroke="var(--ink)" opacity=".75" d="M0 ${PAD.t}V${PAD.t + h}"/>${rows.map((_, i) => `<circle r="4" fill="${colours[i]}" stroke="var(--ground)" stroke-width="2"/>`).join("")}</g></svg>`;
  const box = el("figure", { className: "chart" }), names = plot.names ?? [];
  box.innerHTML = `<figcaption><b>${plot.t}${plot.u ? ` <span style="color:var(--dim);font-weight:400">${plot.u}</span>` : ""}</b>${names.map((n, i) => `<span class="key" style="--c:${colours[i]}">${n}</span>`).join("")}${was ? `<span class="key" style="--c:var(--line)">${was.name}</span>` : ""}${first && rec && plot.k.some(k => rec[k]) ? `<span class="key dot">recorded in Godot</span>` : ""}<output></output></figcaption>${s}`;
  const now = box.querySelector(".now"), out = box.querySelector("output"), dots = [...now.querySelectorAll("circle")];
  box.show = t => {
    const i = clamp(Math.round(t * 120), 0, S.length - 1), ys = rows.map(r => r[i]);
    now.setAttribute("transform", `translate(${X(t).toFixed(1)} 0)`);
    ys.forEach((y, n) => { dots[n].style.display = y === null ? "none" : ""; if (y !== null) dots[n].setAttribute("cy", Y(y).toFixed(1)); });
    out.textContent = ys.map(short).join("  /  ") + (plot.u && plot.u.length < 5 && ys.some(y => y !== null) ? (plot.u === "°" ? "" : " ") + plot.u : "");
  };
  box.time = x => { const r = box.querySelector("svg").getBoundingClientRect(); return clamp(((x - r.left) * W / r.width - PAD.l) / (W - PAD.l - PAD.r), 0, 1) * run.seconds; };
  return box;
}
chart.wide = 700;

/** Data that does not come from a scene: lines or bars, plain or logarithmic, with a value on hover. */
function still(d, W = 640) {
  if (d.curve) { const [kind, a, b, from, by] = d.curve; d = { high: 128, ...d, smooth: true, line: Array.from({ length: 201 }, (_, i) => [i * d.to / 200, from + by * M.share(kind, i * d.to / 200000, a, b)]) }; d.y0 = Math.min(...d.line.map(p => p[1])) - 1e-6; }
  const tight = !!d.series && W < 620, right = tight ? 16 : d.right ?? 16, hues = ["var(--trace)", "var(--what)", "var(--only)"]; // too narrow for names beside the lines: they go above
  const H = d.high ?? 220, L = d.smooth ? 42 : 54, B = d.smooth ? 24 : 40, log = d.log, S = d.series ?? [{ pts: d.line }], all = S.flatMap(s => s.pts), xs = all.map(p => p[0]), ys = all.map(p => p[1]), g = v => log ? Math.log10(v) : v;
  const x0 = d.x0 ?? Math.min(...xs), x1 = d.x1 ?? Math.max(...xs), y0 = d.y0 ?? Math.min(0, ...ys), y1 = d.y1 ?? Math.max(...ys) * 1.06, X = x => L + (W - L - right) * (g(x) - g(x0)) / (g(x1) - g(x0)), Y = y => 14 + (H - 14 - B) * (1 - (g(y) - g(y0)) / (g(y1) - g(y0)));
  const tens = (a, b) => { const o = []; for (let p = Math.ceil(Math.log10(a) - 1e-9); p <= Math.log10(b) + 1e-9; p++) o.push(10 ** p); return o; }, big = n => n >= 1000 ? n.toLocaleString("en").replace(/,/g, " ") : label(n);
  let s = `<svg height="${H}" viewBox="0 0 ${W} ${H}" role="img" aria-label="${esc(d.t)}">`;
  for (const y of log ? tens(y0, y1) : ticksOf(y0, y1, 4)) s += `<path d="M${L} ${Y(y)}H${W - right}" stroke="var(--edge)"/><text x="${L - 8}" y="${Y(y) + 4}" text-anchor="end">${big(y)}</text>`;
  for (const x of log ? tens(x0, x1).filter((_, i) => !tight || i % 2 === 0) : ticksOf(x0, x1, 5)) s += `<text x="${X(x)}" y="${H - B + 18}" text-anchor="middle">${big(x)}${d.smooth && !x ? " ms" : ""}</text>`;
  if (d.xt) s += `<text x="${(L + W) / 2}" y="${H - 4}" text-anchor="middle">${d.xt}</text>`;
  for (const l of d.lines ?? []) s += `<g class="ref"><path d="M${L} ${Y(l.y)}H${W - right}" stroke="var(--dim)" stroke-dasharray="5 4" stroke-width="1.2"/><text x="${L + 6}" y="${Y(l.y) - 6}">${tight && l.short || l.t}</text></g>`;
  S.forEach((r, i) => { const c = hues[i]; s += `<path fill="none" stroke="${c}" stroke-width="2" d="M${r.pts.map(p => `${X(p[0])} ${Y(p[1])}`).join("L")}"/>` + (d.smooth ? [] : r.pts).map(p => `<circle cx="${X(p[0])}" cy="${Y(p[1])}" r="4" fill="${c}" stroke="var(--ground)" stroke-width="2"/>`).join("") + (r.n && !tight ? `<text x="${X(r.pts.at(-1)[0]) + 10}" y="${Y(r.pts.at(-1)[1]) + ((d.lines ?? []).some(l => Math.abs(Y(l.y) - Y(r.pts.at(-1)[1])) < 9) ? -7 : 4)}" style="fill:var(--text)">${r.n}</text>` : ""); });
  const box = el("figure", { className: "chart" });
  box.innerHTML = `<figcaption><b>${d.t}${d.u ? ` <span style="color:var(--dim);font-weight:400">${d.u}</span>` : ""}</b>${tight ? S.map((r, i) => `<span class="key" style="--c:${hues[i]}">${r.n}</span>`).join("") : ""}<output></output></figcaption>${s}</svg>${d.note ? `<p class="small">${esc(d.note)}</p>` : ""}`;
  const svg = box.querySelector("svg"), out = box.querySelector("output"), pts = S.flatMap(r => r.pts.map(p => ({ p, x: X(p[0]), y: Y(p[1]), n: r.n })));
  svg.onpointermove = e => { const r = svg.getBoundingClientRect(), x = (e.clientX - r.left) * W / r.width, y = (e.clientY - r.top) * H / r.height, q = pts.reduce((a, b) => Math.hypot(a.x - x, a.y - y) < Math.hypot(b.x - x, b.y - y) ? a : b); out.textContent = `${q.n ? q.n + ": " : ""}${big(Math.round(q.p[0] * 10) / 10)} → ${big(q.p[1])}`; };
  svg.onpointerleave = () => { out.textContent = ""; };
  return box;
}
window.stillChart = still;

// ─── the sentence ────────────────────────────────────────────────────────────────────────────────────────────────────
const ARG = { in: ["power", "time"], out: ["power", "time"], both: ["power", "time"], follow: ["lag <i>τ</i>"], spring: ["swings", "damping"], decay: ["fading <i>τ</i>"], kick: ["swings", "damping"], shake: ["swings", "fading <i>τ</i>"], hold: ["how long"], fall: ["gravity"] };
function colour(text, book) { // the sentence with a class for each word
  let s = "", at = 0;
  const bad = book.errors.map(e => [e.from, e.to]);
  for (const m of [...book.marks].sort((a, b) => a.from - b.from)) { if (m.from < at) continue; s += esc(text.slice(at, m.from)); const b = bad.some(([a, z]) => m.from < z && m.to > a); s += `<span class="w-${m.role}${b ? " w-bad" : ""}">${esc(text.slice(m.from, m.to))}</span>`; at = m.to; }
  const rest = text.slice(at), wrong = bad.find(([a, z]) => z > at);
  return s + (wrong && rest.trim() ? `<span class="w-bad">${esc(rest)}</span>` : esc(rest)) + "\n";
}
window.colourSentence = colour;

function numbers(marks) { // which numbers a slider can move, and what they are called
  const out = []; let what = "", op = "", kernel = "", arg = 0, tail = "", ev = "", lead = "";
  marks.forEach((m, i) => {
    if (["=", "+", "*"].includes(m.text)) op = m.text;
    if (m.role === "when" && m.kind === "word") { if (["on", "with", "while", "always", "score", "use", "many"].includes(m.text)) { lead = m.text; kernel = ""; tail = ""; } ev = m.text; }
    if (m.role === "what" && m.kind === "word") { if (!["along", "to", "round", "over"].includes(m.text)) { what = m.text; op = ""; } }
    if (m.role === "curve" && m.kind === "word") { kernel = m.text; arg = 0; }
    if (m.role === "only" && m.kind === "word") tail = m.text;
    if (m.kind !== "number") return;
    let name = "", step = 0.05, max;
    const x = +m.text, u = m.unit;
    if (m.role === "curve") { name = ARG[kernel][arg++]; if (name === "power") max = 6; if (name === "damping") max = 1.5; }
    else if (m.role === "only") name = { keep: "speed kept", after: "later by", every: "one every", outside: "zone", size: "size", spread: "spread" }[tail] ?? tail;
    else if (m.role === "when") name = lead === "score" ? ev : lead;
    else { const next = marks.slice(i + 1).find(n => n.role === "what" && n.kind === "word"), after = marks[marks.indexOf(next) + 1]; name = what === "go" ? (after?.text === "up" || next?.text === "to" ? "height" : "distance") : what === "time" ? "pace" : what; if (op === "*") name += " ×"; if (op === "+") name += " +"; if (marks[i + 1]?.text === "..") name += " from"; if (marks[i - 1]?.text === "..") name += " to"; }
    max ??= u === "deg" ? Math.max(90, Math.abs(x) * 2) : u === "" ? Math.max(3, Math.abs(x) * 2) : Math.max(Math.abs(x) * (Math.abs(x) > 4 && u !== "ms" ? 2 : 2.5), { u: 2, ms: 100, hz: 4 }[u] ?? 1);
    let min = x < 0 ? -max : name === "power" ? 0.5 : name === "damping" ? 0.05 : u === "hz" ? 0.5 : u === "ms" ? 10 : u === "u/s2" ? 2 : name === "one every" || name === "height" ? 0.1 : 0; // a jump of no height would end, and jump again, without end
    if (x < 0) max = 0;
    if (/^(stretch|zoom|dist)$/.test(what) && x > 0 && !["curve", "only", "when"].includes(m.role)) min = 0.1; // nothing has no size, and no camera stands in what it films
    if (u === "u/s2") min = Math.max(2, Math.round(x / 8));
    if (u === "ms") step = Math.abs(x) > 60 ? 10 : 2; if (u === "deg") step = 1; if (u === "u" && Math.abs(max) > 4 || u.startsWith("u/")) step = u === "u/s2" ? 1 : 0.1;
    out.push({ i, name, x, u, min, max, step, role: m.role });
  });
  return out;
}

// ─── what else changes when a number does ────────────────────────────────────────────────────────────────────────────
const alike = (n, first) => n.length === first.length && n.every((x, i) => x.name === first[i].name);
const worth = (rule, n) => { try { return new Function("n", "return " + rule)(n.map(x => x.x)); } catch { return NaN; } }; // the rules stand in pages/catalog.mjs
/** Lines and curves that belong to a number of the sentence move with it. If the sentence has another shape they are left out. */
function follow(plots, n, first) {
  const same = alike(n, first), moved = same && n.some((x, i) => x.x !== first[i].x), put = text => text.replace(/\{([^}]+)\}/g, (_, rule) => String(Math.round(worth(rule, n) * 1e6) / 1e6));
  return plots.map(p => ({ ...p, k: p.k.map(k => moved && p.from?.[k] ? put(p.from[k]) : k), lines: p.lines?.filter(l => same || !l.at).map(l => l.at ? { y: worth(l.at, n), t: l.say ? put(l.say) : l.t } : l) }));
}
const row = (run, k) => run.samples.map(reader(k, run)), span = r => { const f = r.filter(Number.isFinite); return f.length ? Math.max(...f) - Math.min(...f) : 0; };
const still3 = (r, i, near) => { const end = r.at(-1); for (let j = i; j < r.length; j++) if (r[j] !== null && end !== null && !(Math.abs(r[j] - end) <= near)) return false; return true; };
const rests = (run, k) => { const r = row(run, k); return still3(r, r.length - 8, span(r) * 0.012); };
const differs = (a, b, keys) => keys.some(k => { const x = row(a, k), y = row(b, k); return x.some((v, i) => i < y.length && Math.abs((v ?? -99) - (y[i] ?? -99)) > 1e-4); });
const leaves = run => run.samples.reduce((far, q) => { for (const o of [[-0.6, -0.6, 0], [0.6, 0.6, 0]]) { const p = project(add(q.pose.at, o), q.eye); far = Math.max(far, p ? Math.max(Math.abs(p[0] / VIEW.w * 2 - 1), Math.abs(p[1] / VIEW.h * 2 - 1)) : 9); } return far; }, 0);
/** Plays a changed sentence. What came to rest before is given the time to do so again, and the camera steps back if the body would leave the picture. */
function fitted(spec, book, first) {
  const keys = wanted(spec.plots), short = spec.seconds; let run = M.run(spec, book, keys);
  if (first.rest.some(k => !rests(run, k))) {
    spec.seconds = short * 4; const long = M.run(spec, book, keys), rows = first.rest.map(k => [row(long, k), 0]).map(([r]) => [r, span(r) * 0.012]); let i = Math.round(short * 120);
    if (rows.every(([r, d]) => still3(r, r.length - 8, d))) while (i < long.samples.length - 1 && !rows.every(([r, d]) => still3(r, i, d))) i += 6; else i = Math.round(short * 2.5 * 120);
    spec.seconds = Math.min(short * 4, Math.ceil((i / 120 + 0.12) * 10) / 10); run = M.run(spec, book, keys);
  }
  const steers = book.marks.some(m => m.role === "what" && /^(zoom|dist|yaw|pitch|roll)$/.test(m.text)), room = 0.97;
  if (!steers && leaves(run) > Math.max(room, first.out + 0.02)) for (let i = 0, away = spec.motion.away; i < 5 && leaves(run) > room; i++) { away *= clamp(leaves(run) / room * 1.03, 1.05, 2.5); spec.motion = { ...spec.motion, away }; run = M.run(spec, book, keys); }
  return run;
}

// ─── a plate ─────────────────────────────────────────────────────────────────────────────────────────────────────────
const PLAY = '<svg viewBox="0 0 12 12"><path d="M2 0l10 6-10 6z"/></svg>', STOP = '<svg viewBox="0 0 12 12"><path d="M1 0h3.4v12H1zM7.6 0H11v12H7.6z"/></svg>';

class Plate {
  constructor(box) {
    this.box = box; this.id = box.dataset.id; this.e = entries[this.id]; this.say = this.e.say; this.way = null; this.t = 0; this.near = false; this.held = calm; this.scrub = null;
    this.film = box.querySelector("video"); this.canvas = box.querySelector("canvas"); this.pre = box.querySelector(".editor pre"); this.area = box.querySelector("textarea"); this.fault = box.querySelector(".fault");
    this.slides = box.querySelector(".sliders"); this.charts = box.querySelector(".charts"); this.hud = box.querySelector(".hud"); this.bar = box.querySelector(".play input"); this.run = box.querySelector(".play .run"); this.modes = [...box.querySelectorAll("[data-mode]")]; this.mode = this.film ? "film" : "live";
    this.book = this.reads();
    if (this.film) this.film.poster = THEME.of(this.film.dataset.poster);
  }
  reads() { return new M.Book(words + (this.e.scene?.crowd ? "\nsignal strength" : "")); }
  repaint() { // the page has changed between dark and light
    if (this.film) { this.film.poster = THEME.of(this.film.dataset.poster); if (this.film.src) { this.film.src = THEME.of(this.film.dataset.src); this.film.load(); } }
    if (this.awake) this.draw();
  }
  wake() { // the first time it comes near the screen
    if (this.awake) return; this.awake = true;
    if (this.e.scene.shader) { this.fixed(); return; }
    this.area.value = this.say;
    this.area.oninput = () => { this.say = this.area.value; this.play(true); };
    this.run.onclick = () => { this.held = !this.held; if (!this.held && this.t >= this.seconds - 0.02) this.t = 0; this.sync(); };
    this.bar.oninput = () => { this.held = true; this.t = this.bar.value / 1000 * this.seconds; this.sync(); };
    for (const b of this.modes) b.onclick = () => { if (b.dataset.mode === "film" && this.changed) this.reset(); this.mode = b.dataset.mode; if (this.film.readyState) this.film.currentTime = clamp(this.t - TICK, 0, this.film.duration - 0.001); this.sync(); };
    for (const b of this.box.querySelectorAll("[data-way]")) b.onclick = () => {
      const n = +b.dataset.way; if (n < 0) { this.reset(); return; }
      this.way = this.e.ways[n]; this.say = this.area.value = M.stage(this.e, this.way).say; this.t = 0; this.held = false; this.play();
    };
    this.area.value = this.say;
    this.canvas.onpointerdown = () => this.run.click();
    let wide = 0;
    new ResizeObserver(() => { const w = Math.round(this.canvas.clientWidth); if (w && w !== wide) { wide = w; if (this.result) { this.draw(); this.chart(); } } }).observe(this.canvas);
    this.play();
  }
  fixed() { // only a film: nothing to change
    this.seconds = this.e.scene.seconds;
    this.book.load(this.say); if (this.pre) this.pre.innerHTML = colour(this.say, this.book);
    this.run.onclick = () => { this.held = !this.held; this.sync(); };
    this.bar.oninput = () => { this.held = true; this.t = this.bar.value / 1000 * this.seconds; this.sync(); };
    for (const d of [this.e.data ?? []].flat()) this.charts.append(still(d, Math.max(300, Math.min(960, this.charts.clientWidth))));
    this.sync();
  }
  reset() { this.way = null; this.say = this.area.value = this.e.say; this.mode = "film"; this.t = 0; if (this.film.readyState) this.film.currentTime = 0; this.play(); }
  get changed() { return !!this.way || this.say !== this.e.say; }
  play(typed) { // reads the sentence and works the scene out
    const spec = M.stage(this.e, this.way ?? {}); spec.say = this.say;
    const good = this.book.load(this.say), marks = this.book.marks;
    this.pre.innerHTML = colour(this.say, this.book);
    this.fault.textContent = good ? "" : `${this.book.errors[0].what}. The last good sentence keeps playing.`;
    if (!good) return;
    const first = this.before(), n = numbers(marks), own = this.say !== first.say;
    spec.plots = follow(spec.plots, n, first.numbers); this.result = own ? fitted(spec, this.book, first) : first.run; this.seconds = this.result.seconds; this.plots = spec.plots;
    const was = own ? first : this.way ? this.before({}) : null, same = was && was.plots.length === this.plots.length && was.plots.every((p, i) => p.t === this.plots[i].t && p.k.length === this.plots[i].k.length);
    this.was = same ? { run: was.run, plots: was.plots, name: own && this.way ? "before" : "as filmed" } : null;
    if (own && !this.plots.some(p => differs(this.result, first.run, p.k))) { // the charts do not show what was changed: one more that does
      const seen = this.e.scene.target ? [{ k: ["target.pos.x"], t: "Place of the target", u: "u" }, { k: ["target.stretch"], t: "Length of the target", u: "u" }] : [], things = [...new Set(this.result.thrown.map(e => e.thing))], also = [...ALSO, ...seen, ...things.flatMap(t => [{ k: ["count." + t], t: `How many: ${t}`, u: "", step: 1 }, { k: ["size." + t], t: `Size: ${t}`, u: "u" }])].find(p => differs(this.result, first.run, p.k));
      if (also) { this.plots = [also, ...this.plots]; if (this.was) this.was = { ...this.was, plots: [also, ...this.was.plots] }; }
    }
    this.law(n, first.numbers);
    if (this.changed) this.mode = "live"; else if (typed) this.mode = "film";
    this.sliders(marks); this.chart(); this.press();
    this.sync(); this.draw();
  }
  before(way = this.way ?? {}) { // the scene as it was filmed, or as this "what if" has it, before anybody touched it
    const key = way.n ?? ""; this.kept ??= new Map();
    if (!this.kept.has(key)) { const spec = M.stage(this.e, way), book = this.reads(); book.load(spec.say); const n = numbers(book.marks); spec.plots = follow(spec.plots, n, n); const run = M.run(spec, book, wanted(spec.plots)); this.kept.set(key, { say: spec.say, numbers: n, plots: spec.plots, run, rest: spec.plots.flatMap(p => p.k).filter(k => rests(run, k)), out: leaves(run) }); }
    return this.kept.get(key);
  }
  law(n, first) { // the numbers in a formula are those of the sentence
    const same = alike(n, first); for (const e of this.box.querySelectorAll("[data-live]")) { e.dataset.first ??= e.textContent; const x = same ? worth(e.dataset.live, n) : NaN; e.textContent = Number.isFinite(x) ? String(Math.round(x * 10 ** (e.dataset.to ?? 1)) / 10 ** (e.dataset.to ?? 1)) : e.dataset.first; }
  }
  press() {
    const n = this.way ? this.e.ways.indexOf(this.way) : -1, own = this.say !== M.stage(this.e, this.way ?? {}).say;
    for (const b of this.box.querySelectorAll("[data-way]")) b.setAttribute("aria-pressed", +b.dataset.way === n && !own);
    const p = this.box.querySelector(".whatif p"); if (p) p.innerHTML = own ? "Your own version. It plays in the browser; the film shows the sentence as it was." : this.way ? this.way.t : p.dataset.rest;
  }
  sliders(marks) {
    const all = numbers(marks), idle = alike(all, this.before().numbers) ? this.e.idle?.[this.way?.n ?? ""] ?? [] : []; // numbers that change nothing in this scene get no slider
    const list = all.filter((_, i) => !idle.includes(i)).slice(0, 10), key = [this.way ? this.e.ways.indexOf(this.way) : -1, ...list.map(n => n.name + n.i)].join();
    if (key !== this.key) { // new ones only when the sentence has another shape: a slider must not vanish under the finger
      this.key = key; this.slides.replaceChildren(...list.map(n => {
        const input = el("input", { type: "range", min: n.min, max: n.max, step: n.step, value: n.x }), out = el("output"), row = el("label", {}, el("span", { innerHTML: n.name }), input, out);
        input.style.setProperty("--c", n.role === "curve" ? "var(--curve)" : n.role === "only" ? "var(--only)" : n.role === "when" ? "var(--when)" : "var(--text)");
        input.oninput = () => { const m = this.book.marks[n.i]; this.say = this.area.value = this.say.slice(0, m.from) + (+(+input.value).toFixed(3)) + m.unit + this.say.slice(m.to); this.play(); };
        row.input = input; row.out = out; return row;
      }));
    }
    [...this.slides.children].forEach((row, i) => { const n = list[i]; if (document.activeElement !== row.input) row.input.value = n.x; row.input.style.setProperty("--at", clamp((n.x - row.input.min) / (row.input.max - row.input.min) * 100, 0, 100) + "%"); row.out.textContent = `${label(n.x)}${n.u === "deg" ? "°" : n.u ? " " + n.u.replace("s2", "s²").replace("hz", "Hz") : ""}`; });
  }
  chart() {
    chart.wide = this.charts.clientWidth || 700;
    const rec = this.changed ? null : this.e.rec;
    this.shown = this.plots.map((p, i) => chart(this.result, p, i === this.plots.length - 1, rec, !i, this.was && { run: this.was.run, plot: this.was.plots[i], name: this.was.name }));
    this.charts.replaceChildren(...this.shown);
    for (const c of this.shown) { const svg = c.querySelector("svg"); svg.onpointermove = e => { this.scrub = c.time(e.clientX); this.t = this.scrub; this.sync(); }; svg.onpointerleave = () => { this.scrub = null; this.sync(); }; svg.onpointerdown = e => { this.held = true; this.scrub = c.time(e.clientX); this.t = this.scrub; this.sync(); }; }
    const table = this.box.querySelector(".numbers"); if (table?.open) this.table(table);
    if (table) table.ontoggle = () => table.open && this.table(table);
  }
  table(box) {
    const { samples: S } = this.result, keys = [...new Set(this.plots.flatMap(p => p.k.map((k, i) => JSON.stringify([k, p.names?.[i] ?? p.t, p.u]))))].map(k => JSON.parse(k)), get = keys.map(([k]) => reader(k, this.result)), rec = this.changed ? null : this.e.rec;
    const rows = []; for (let i = 0; i < S.length; i += 2) rows.push([Math.round(S[i].t * 1e4) / 10, ...get.flatMap((g, n) => rec?.[keys[n][0]] ? [g(S[i]), rec[keys[n][0]][i / 2]] : [g(S[i])])]);
    const head = ["Time (ms)", ...keys.flatMap(([k, n, u]) => rec?.[k] ? [`${n} (${u}), calculated`, `${n} (${u}), Godot`] : [`${n}${u ? ` (${u})` : ""}`])];
    const csv = [head.map(h => `"${h}"`), ...rows].map(r => r.join(",")).join("\n"), copy = el("button", { textContent: "Copy all as CSV" });
    copy.onclick = async () => { try { await navigator.clipboard.writeText(csv); copy.textContent = "Copied"; } catch { copy.textContent = "The browser did not allow it"; } setTimeout(() => { copy.textContent = "Copy all as CSV"; }, 1600); };
    const wrap = el("div", { className: "tablebox", tabIndex: 0 }); wrap.innerHTML = `<table><thead><tr>${head.map(h => `<th>${h}</th>`).join("")}</tr></thead><tbody>${rows.filter((_, i) => i % 3 === 0).map(r => `<tr>${r.map((x, i) => `<td>${i ? (x === null || x === undefined ? "–" : (Math.round(x * 1e4) / 1e4).toFixed(4).replace("-", "−")) : x}</td>`).join("")}</tr>`).join("")}</tbody></table>`;
    box.querySelectorAll(":scope > :not(summary)").forEach(e => e.remove()); box.append(wrap, copy);
  }
  sync() { // film, clock and buttons agree
    const film = this.mode === "film" && this.film, going = this.near && !this.held && this.scrub === null && !document.hidden;
    if (this.film) {
      this.film.style.opacity = film ? 1 : 0;
      if (this.near && film && !this.film.src) { this.film.preload = "auto"; this.film.src = THEME.of(this.film.dataset.src); this.film.onloadeddata = () => this.sync(); this.film.onseeked = () => this.draw(); this.film.onerror = () => { if (this.film.src && this.result) { this.mode = "live"; this.sync(); } }; }
      if (this.film.readyState) { this.film.playbackRate = speed; if (going && film) this.film.play().catch(() => {}); else { this.film.pause(); if (film) this.film.currentTime = clamp(this.t - TICK, 0, this.film.duration - 0.001); } }
    }
    for (const b of this.modes) b.setAttribute("aria-pressed", b.dataset.mode === this.mode);
    this.run.innerHTML = this.held ? PLAY : STOP; this.run.setAttribute("aria-label", this.held ? "Play" : "Pause");
    this.going = going; if (!going) this.draw();
    if (going) start();
  }
  beat(dt) {
    if (!this.going) return;
    if (this.mode === "film" && this.film) { if (this.film.readyState < 2) return; this.t = Math.min(this.seconds, this.film.currentTime + TICK); }
    else { this.t += dt * speed; if (this.t > this.seconds + 0.25) this.t = 0; }
    this.draw();
  }
  draw() {
    const t = Math.min(this.t, this.seconds ?? 0);
    this.bar.value = t / this.seconds * 1000; this.bar.style.setProperty("--at", t / this.seconds * 100 + "%");
    this.hud.textContent = `${String(Math.round(t * 1000)).padStart(4, " ")} ms`;
    if (!this.result) return;
    const c = this.canvas, w = c.clientWidth, k = Math.min(2, devicePixelRatio || 1) * w / VIEW.w; if (!w) return;
    if (c.width !== Math.round(VIEW.w * k)) { c.width = Math.round(VIEW.w * k); c.height = Math.round(VIEW.h * k); }
    const ctx = c.getContext("2d"), q = moment(this.result, t), pen = new Pen(ctx, q.eye); pen.big = clamp(VIEW.w / w * 0.92, 1, 2.1);
    ctx.setTransform(1, 0, 0, 1, 0, 0); ctx.clearRect(0, 0, c.width, c.height); ctx.setTransform(k, 0, 0, k, 0, 0); ctx.lineJoin = "round";
    if (this.mode === "live") { drawWorld(pen, this.result, q); drawThings(pen, this.result, q); }
    const still = calm && this.held && this.t === 0;
    if (this.mode === "live") pen.cube(q.pose, { flash: q.flash });
    drawMarks(pen, this.result, still ? moment(this.result, 0) : q, still);
    for (const s of this.shown ?? []) s.show(t);
  }
}

document.addEventListener("theme", paint); // before all that draw

// ─── the two plates that are not scenes ──────────────────────────────────────────────────────────────────────────────
const panels = {
  tick(box) { // T7: what happens inside three ticks
    let hz = 60; const draw = () => {
      const W = Math.max(330, box.clientWidth), all = 100, X = t => 92 + (W - 106) * t / all, tick = 1000 / hz, n = Math.ceil(tick / 1000 * 120 - 0.01), step = tick / n, land = 37.4, heard = Math.ceil(land / step) * step;
      let s = `<svg viewBox="0 0 ${W} 268" height="268" role="img" aria-label="Ticks, steps and pictures on a line of time">`;
      const lane = (y, name, gap, colour, h) => { s += `<text x="0" y="${y + h / 2 + 4}" style="fill:var(--text)">${name}</text>`; for (let t = 0; t < all - 0.01; t += gap) s += `<rect x="${X(t) + 1}" y="${y}" width="${Math.max(1, X(Math.min(all, t + gap)) - X(t) - 2)}" height="${h}" rx="2" fill="${colour}"/>`; };
      lane(34, "ticks", tick, "var(--edge)", 34); lane(78, "steps", step, "color-mix(in srgb, var(--line) 55%, var(--ground))", 24);
      for (let t = 0; t < all; t += tick) s += `<text x="${X(t) + 8}" y="55">${label(Math.round(tick * 10) / 10)} ms</text>`;
      s += `<text x="0" y="135" style="fill:var(--text)">pictures</text>`; for (let t = 0; t <= all; t += 1000 / 144) s += `<path d="M${X(t)} 122V140" stroke="var(--text)"/>`;
      s += `<path d="M${X(land)} 22V176" stroke="var(--when)" stroke-width="1.6"/><text x="${X(land) - 7}" y="18" text-anchor="end" style="fill:var(--when)">the feet touch the floor</text>`;
      s += `<path d="M${X(heard)} 78V176" stroke="var(--trace)" stroke-width="1.6"/><path d="M${X(land)} 168H${X(heard)}" stroke="var(--trace)" stroke-width="7"/>`;
      s += `<text x="${X(heard) + 8}" y="172" style="fill:var(--text)">heard here, ${label(Math.round((heard - land) * 10) / 10)} ms late</text><text x="${X(land) - 7}" y="206" text-anchor="end">the answer begins here …</text><text x="${X(heard) + 8}" y="206">… and is moved on to here at once</text><path d="M${X(land)} 214C${X(land)} 236 ${X(heard)} 236 ${X(heard)} 214" fill="none" stroke="var(--dim)"/>`;
      for (let t = 0; t <= all; t += 20) s += `<text x="${X(t)}" y="262" text-anchor="middle">${t}${t ? "" : " ms"}</text>`;
      box.innerHTML = s + "</svg>";
    };
    for (const b of box.parentNode.querySelectorAll("[data-hz]")) b.onclick = () => { hz = +b.dataset.hz; for (const o of box.parentNode.querySelectorAll("[data-hz]")) o.setAttribute("aria-pressed", o === b); draw(); };
    draw(); new ResizeObserver(draw).observe(box); return null;
  },
  between(box) { // S1: a body at 12 u/s on a screen with 240 pictures a second, sixteen times slower
    const c = el("canvas", { className: "pane" }); c.style.cssText = "width:100%;aspect-ratio:2;display:block"; box.append(c); let t = 0;
    const draw = dt => {
      t = (t + dt / 16) % 0.4; const w = c.clientWidth, k = Math.min(2, devicePixelRatio || 1) * w / VIEW.w; if (!w) return; if (c.width !== Math.round(VIEW.w * k)) { c.width = Math.round(VIEW.w * k); c.height = Math.round(VIEW.h * k); }
      const x = c.getContext("2d"), big = clamp(VIEW.w / w * 0.92, 1, 2.1), shown = Math.floor(t * 240) / 240, n = Math.floor(shown * 60 + 1e-6), at = s => 90 + s * 12 * 180, size = 92, font = s => { x.font = `500 ${s * big}px Archivo, sans-serif`; };
      x.setTransform(k, 0, 0, k, 0, 0); x.clearRect(0, 0, VIEW.w, VIEW.h);
      [[110, n * TICK, "Without help: the body waits for the next tick", CURVE], [370, Math.max(0, (shown * 60 - 1) * TICK), "With interpolation: every picture shows another place", WHAT]].forEach(([y, s, name, colour2], row) => {
        x.strokeStyle = LINE; x.lineWidth = 1.5; x.beginPath(); x.moveTo(40, y + size); x.lineTo(1080, y + size); x.stroke();
        for (let i = 0; i <= Math.floor(shown * 240 + 1e-6); i++) { const p = i / 240, z = row ? Math.max(0, p - TICK) : Math.floor(p * 60 + 1e-6) * TICK; x.fillStyle = colour2; x.globalAlpha = 0.75; x.fillRect(at(z) + size / 2 - 1.5, y + size + 12, 3, row ? 14 : 14); x.globalAlpha = 1; }
        x.fillStyle = GREY; x.fillRect(at(s), y, size, size); x.fillStyle = TEXT; font(19); x.textAlign = "left"; x.fillText(name, 40, y - 26);
      });
      font(15); x.fillStyle = DIM; x.fillText(`${(shown * 1000).toFixed(1)} ms · tick ${n} · picture ${Math.floor(shown * 240 + 1e-6)}   (16 times slower)`, 40, 538);
    };
    draw(0.8); document.addEventListener("theme", () => draw(0)); return { beat: draw };
  },
};

// ─── who is on the screen ────────────────────────────────────────────────────────────────────────────────────────────
const plates = [...document.querySelectorAll(".entry[data-plate]")].map(b => new Plate(b)), live = new Set();
let last = 0, ticking = false;
function start() { if (!ticking) { ticking = true; last = 0; requestAnimationFrame(tick); } }
function tick(now) {
  const dt = last ? Math.min(0.1, (now - last) / 1000) : 0; last = now; let any = false;
  for (const p of live) { p.beat(dt); any ||= p.going !== false; }
  ticking = any; if (any) requestAnimationFrame(tick);
}
const near = new IntersectionObserver(list => { for (const e of list) { const p = e.target.plate; p.near = e.isIntersecting; if (p.near) { p.wake(); live.add(p); } else { live.delete(p); if (p.film?.src) { p.film.pause(); p.film.removeAttribute("src"); p.film.load(); } } p.sync(); } }, { rootMargin: "80px" });
for (const p of plates) { const f = p.box.querySelector(".plate"); f.plate = p; near.observe(f); }
for (const box of document.querySelectorAll("[data-panel]")) { const p = panels[box.dataset.panel](box); if (p) { p.going = !calm; new IntersectionObserver(([e]) => { if (e.isIntersecting && !calm) { live.add(p); start(); } else live.delete(p); }).observe(box); } }
for (const box of document.querySelectorAll("[data-still]")) { const d = JSON.parse(box.dataset.still), draw = () => box.replaceChildren(still(d, Math.max(320, Math.min(d.wide ?? 860, box.clientWidth)))); draw(); let w = box.clientWidth; new ResizeObserver(() => { if (box.clientWidth !== w) { w = box.clientWidth; draw(); } }).observe(box); }
document.addEventListener("visibilitychange", () => { for (const p of live) p.sync?.(); });
for (const b of document.querySelectorAll("[data-speed]")) b.onclick = () => { speed = +b.dataset.speed; for (const o of document.querySelectorAll("[data-speed]")) o.setAttribute("aria-pressed", o === b); for (const p of live) { p.held = false; p.sync?.(); } };

// the index beside the text follows the reader
const links = new Map([...document.querySelectorAll(".rail li a")].map(a => [a.hash.slice(1), a]));
const spy = () => { let at = ""; for (const s of document.querySelectorAll(".entry")) if (s.getBoundingClientRect().top < innerHeight * 0.4) at = s.id; for (const [id, a] of links) a.classList.toggle("here", id === at); };
const here = document.querySelector(".rail > .here"); if (here) here.parentNode.scrollLeft = here.offsetLeft - 18; // on a phone the sections stand in one row
let waiting = false; addEventListener("scroll", () => { if (!waiting) { waiting = true; setTimeout(() => { waiting = false; spy(); }, 90); } }, { passive: true }); spy();
document.addEventListener("theme", () => { for (const p of plates) p.repaint(); });
window.PLATES = plates; plates.reader = reader; plates.colours = () => ({ INK, TEXT, DIM, WHEN, WHAT, CURVE, ONLY, GROUND, LINE, GREY, HOT });
})();
