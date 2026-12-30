/* The library once more, in JavaScript, so that a sentence can be changed and played on a page.
   Every part has the name it has in addons/gogomotion. pages/parity.mjs compares it with recordings from Godot. */
const Motion = (() => {
"use strict";

// --- numbers and vectors: a vector is an array of three ------------------------------------------------------------
const TAU = Math.PI * 2, FOREVER = 1e9, ENOUGH = 1e-6, STEP_UP = 0.6, RAD = Math.PI / 180;
const clamp = (x, lo, hi) => Math.min(hi, Math.max(lo, x));
const lerpf = (a, b, t) => a + (b - a) * t;
const isV = Array.isArray;
const add = (a, b) => isV(a) ? [a[0] + b[0], a[1] + b[1], a[2] + b[2]] : a + b;
const sub = (a, b) => isV(a) ? [a[0] - b[0], a[1] - b[1], a[2] - b[2]] : a - b;
const mul = (a, k) => isV(a) ? [a[0] * k, a[1] * k, a[2] * k] : a * k;
const lerp = (a, b, t) => isV(a) ? [lerpf(a[0], b[0], t), lerpf(a[1], b[1], t), lerpf(a[2], b[2], t)] : lerpf(a, b, t);
const dot = (a, b) => a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
const cross = (a, b) => [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]];
const len = a => Math.hypot(a[0], a[1], a[2]);
const norm = a => { const l = len(a); return l > 0 ? mul(a, 1 / l) : [0, 0, 0]; };
const level = a => [a[0], 0, a[2]];
const O = [0, 0, 0], UP = [0, 1, 0], RIGHT = [1, 0, 0], BACK = [0, 0, 1];
const smoothstep = (a, b, x) => { const s = clamp((x - a) / (b - a), 0, 1); return s * s * (3 - 2 * s); };
const wrapf = (x, lo, hi) => { const r = hi - lo; return x - r * Math.floor((x - lo) / r); };

// a basis is its three columns
const ID = [RIGHT, UP, BACK];
const turn = (axis, a) => { // around a unit vector
  const c = Math.cos(a), s = Math.sin(a), [x, y, z] = axis, k = 1 - c;
  return [[c + x * x * k, y * x * k + z * s, z * x * k - y * s], [x * y * k - z * s, c + y * y * k, z * y * k + x * s], [x * z * k + y * s, y * z * k - x * s, c + z * z * k]];
};
const apply = (b, v) => [b[0][0] * v[0] + b[1][0] * v[1] + b[2][0] * v[2], b[0][1] * v[0] + b[1][1] * v[1] + b[2][1] * v[2], b[0][2] * v[0] + b[1][2] * v[1] + b[2][2] * v[2]];
const times = (a, b) => b.map(c => apply(a, c));
const scaled = (b, s) => [mul(b[0], s[0]), mul(b[1], s[1]), mul(b[2], s[2])];
const heading = way => Math.hypot(way[0], way[2]) > 0.01 ? turn(UP, Math.atan2(-way[2], way[0])) : ID;

// --- gogomotion_kernel.gd ------------------------------------------------------------------------------------------------
const NAMES = ["none", "in", "out", "both", "follow", "spring", "decay", "kick", "shake", "hold", "fall"];
const returns = kind => ["decay", "kick", "shake", "hold"].includes(kind);

const swings = new Map();
function hash(n) { // Godot's hash() of a whole number
  const M = (1n << 64n) - 1n;
  let v = BigInt.asUintN(64, BigInt(n));
  v = ((~v & M) + (v << 18n)) & M; v ^= v >> 31n; v = v * 21n & M; v ^= v >> 11n; v = v + (v << 6n) & M; v ^= v >> 22n;
  return Number(v & 0xffffffffn);
}
function swing(n, dice) {
  const key = n * 7919 + dice;
  if (!swings.has(key)) swings.set(key, 0.4 + 0.6 * (hash(key) % 1000) / 1000);
  const size = n === 0 ? 1 : swings.get(key);
  return n % 2 === 0 ? size : -size;
}
function tremble(cycles, dice) {
  const half = cycles * 2, n = Math.floor(half);
  return lerpf(swing(n, dice), swing(n + 1, dice), smoothstep(0, 1, half - n));
}
const slowPart = (w, b) => w * (b - Math.sqrt(b * b - 1));

function share(kind, t, a = 0, b = 0, dice = 0) {
  if (t < 0) return 0;
  const s = clamp(t / b, 0, 1), w = TAU * a;
  switch (kind) {
    case "in": return s ** a;
    case "out": return 1 - (1 - s) ** a;
    case "both": return s < 0.5 ? 0.5 * (2 * s) ** a : 1 - 0.5 * (2 - 2 * s) ** a;
    case "follow": return 1 - Math.exp(-t / a);
    case "spring": {
      if (Math.abs(b - 1) < 1e-4) return 1 - (1 + w * t) * Math.exp(-w * t);
      if (b > 1) { const slow = slowPart(w, b), quick = w * w / slow; return 1 - (quick * Math.exp(-slow * t) - slow * Math.exp(-quick * t)) / (quick - slow); }
      const wd = w * Math.sqrt(1 - b * b);
      return 1 - Math.exp(-b * w * t) * (Math.cos(wd * t) + b * w / wd * Math.sin(wd * t));
    }
    case "decay": return Math.exp(-t / a);
    case "kick": {
      if (Math.abs(b - 1) < 1e-4) return w * t * Math.exp(1 - w * t);
      if (b > 1) { const slow = slowPart(w, b), quick = w * w / slow, top = Math.log(quick / slow) / (quick - slow); return (Math.exp(-slow * t) - Math.exp(-quick * t)) / (Math.exp(-slow * top) - Math.exp(-quick * top)); }
      const wd = w * Math.sqrt(1 - b * b), peak = Math.atan2(Math.sqrt(1 - b * b), b) / wd;
      return Math.exp(-b * w * (t - peak)) * Math.sin(wd * t) / Math.sin(wd * peak);
    }
    case "shake": return tremble(t * a, dice) * (b > 0 ? Math.exp(-t / b) : 1);
    case "hold": return t < a - 1e-6 ? 1 : 0;
  }
  return 1;
}

function length(kind, a = 0, b = 0) {
  switch (kind) {
    case "in": case "out": case "both": return b;
    case "follow": return 7 * a;
    case "spring": case "kick": return b < 1 ? Math.max(5 / b, 8) / (TAU * a) : 8 / slowPart(TAU * a, b);
    case "decay": return 6 * a;
    case "shake": return b > 0 ? 6 * b : FOREVER;
    case "hold": return a;
  }
  return 0;
}

// --- gogomotion_book.gd --------------------------------------------------------------------------------------------------
const ARGS = { in: ["", "ms"], out: ["", "ms"], both: ["", "ms"], follow: ["ms"], spring: ["hz", ""], decay: ["ms"], kick: ["hz", ""], shake: ["hz", "ms?"], hold: ["ms"], fall: ["u/s2"] };
const TOKEN = /\s*(?:(-?\d+(?:\.\d+)?)(u\/s2|u\/s|u|ms|deg|hz)?(?![\w/])|(\.\.)|([a-z][a-z0-9_]*)|([=+*(),;:.]))/y;

/* Besides the sentences it keeps what each word is for (when, what, amount, curve, only), so that a page can colour them. */
class Book {
  constructor(words) {
    this.words = {};
    for (const line of words.split("\n")) {
      const w = line.split("#")[0].split(" ").filter(Boolean);
      for (const one of w.slice(1)) (this.words[w[0]] ??= {})[one.split(":")[0]] = one.split(":")[1] ?? "";
    }
  }
  load(text) {
    const found = {};
    this.errors = []; this.marks = []; this.lets = {};
    let from = 0;
    text.split("\n").forEach((raw, n) => {
      const line = raw.split("#")[0];
      if (line.length < raw.length) this.marks.push({ from: from + line.length, to: from + raw.length, role: "note" });
      this.fault = ""; this.base = from; from += raw.length + 1;
      if (!line.trim()) return;
      this.tokenize(line.trimEnd());
      if (!this.fault) {
        if (this.peek()[1] === "let") {
          this.take(); const name = this.take()[1]; this.expect("="); const v = this.take("amount"); this.lets[name] = [+v[1], v[2]];
        } else {
          this.role = "id";
          const id = this.id(); this.expect(":");
          const parts = [];
          while (!this.fault) { parts.push(this.part()); if (this.peek()[0] === "end") break; this.role = "sign"; this.expect(";"); }
          if (found[id]) this.refuse(id + " is already defined");
          found[id] = parts;
        }
      }
      if (this.fault) this.errors.push({ line: n + 1, what: this.fault, from: this.bad?.[3] ?? this.base, to: this.bad?.[4] ?? this.base + line.length });
    });
    if (!this.errors.length) this.sentences = found;
    return !this.errors.length;
  }
  tokenize(line) {
    this.tokens = []; this.at = 0; this.bad = null;
    let i = 0;
    while (i < line.length) {
      TOKEN.lastIndex = i;
      const m = TOKEN.exec(line);
      if (!m) { this.bad = [0, 0, 0, this.base + i, this.base + line.length]; this.refuse(`cannot read '${line.slice(i, i + 20).trim()}'`); return; }
      const start = this.base + i + m[0].length - m[0].trimStart().length, end = this.base + TOKEN.lastIndex;
      i = TOKEN.lastIndex;
      if (m[1]) this.tokens.push(["number", m[1], m[2] ?? "", start, end]);
      else if (m[3]) this.tokens.push(["range", "..", "", start, end]);
      else if (m[4]) this.tokens.push(["word", m[4], "", start, end]);
      else this.tokens.push(["sign", m[5], "", start, end]);
    }
  }
  peek() { return this.tokens[this.at] ?? ["end", "", "", this.tokens.at(-1)?.[4] ?? 0, this.tokens.at(-1)?.[4] ?? 0]; }
  take(role = this.role) {
    const t = this.peek();
    this.at++;
    if (t[0] !== "end") this.marks.push({ from: t[3], to: t[4], role, kind: t[0], text: t[1], unit: t[2] });
    this.last = t;
    return t;
  }
  expect(text) { const t = this.take(); if (t[1] !== text) this.refuse(`expected '${text}', found '${t[1]}'`); }
  refuse(why) { if (!this.fault) { this.fault = why; this.bad ??= this.last; } }
  knows(kind, word) { return this.words[kind]?.[word] !== undefined; }
  word(kind) { const t = this.take(); if (t[0] !== "word" || !this.knows(kind, t[1])) this.refuse(`'${t[1]}' is not a known ${kind}`); return t[1]; }
  number(unit) {
    const t = this.take();
    let value = t[0] === "number" ? +t[1] : 0, found = t[2];
    if (t[0] === "word" && this.lets[t[1]]) [value, found] = this.lets[t[1]];
    else if (t[0] !== "number") this.refuse(`expected a number, found '${t[1]}'`);
    if (found !== unit) this.refuse(`${t[1]}${found} should be ${unit ? "in " + unit : "a plain number"}`);
    return unit === "ms" ? value / 1000 : value;
  }
  id() { const g = this.take()[1]; this.expect("."); return g + "." + this.take()[1]; }
  named(kind) {
    const words = [this.word(kind)];
    if (this.peek()[1] === "(") {
      this.take();
      while (!this.fault) {
        const t = this.take();
        if (t[0] !== "word" && t[0] !== "number") this.refuse(`bad argument '${t[1]}'`);
        words.push(t[1]);
        if (this.peek()[1] !== ",") break;
        this.take();
      }
      this.expect(")");
    }
    return words;
  }
  part() {
    this.role = "when";
    const p = { lead: this.word("lead") };
    if (p.lead === "score") {
      p.steps = [];
      while (!this.fault) { p.steps.push([this.named("event"), this.number("ms")]); if (this.peek()[1] !== ",") break; this.take(); }
      return p;
    }
    if (p.lead === "use") { p.ids = []; while (!this.fault) { p.ids.push(this.id()); if (this.peek()[1] !== ",") break; this.take(); } return p; }
    if (p.lead === "many") {
      p.count = this.number(""); this.expect("of"); p.id = this.id(); this.expect("vary"); p.low = this.number(""); this.expect(".."); p.high = this.number(""); this.expect("seed"); p.dice = this.number("");
      return p;
    }
    if (p.lead === "on") p.event = this.named("event");
    if (p.lead === "with") p.signal = this.word("signal");
    if (p.lead === "while") p.state = this.named("state").join("/");
    p.clauses = [];
    while (!this.fault) { p.clauses.push(this.clause()); if (this.peek()[1] !== ",") break; this.role = "sign"; this.take(); }
    return p;
  }
  clause() {
    const c = { kind: "set", subject: "actor", channel: "", key: "", op: "=", lo: 1, hi: 1, place: [], named: "", guide: "", thing: "", count: 0, kernel: "none", a: 0, b: 0, at: [], along: [], inside: [], outside: 0,
      after: 0, every: 0, every_u: 0, cond: "", by: "", keep: 0, then: [], size: [], spread: 0 };
    this.role = "what";
    if (this.peek()[1] === "emit") {
      this.take(); c.kind = "emit"; c.thing = this.word("thing");
      if (this.peek()[0] === "number") { this.role = "amount"; c.count = Math.trunc(this.number("")); }
    } else {
      c.subject = this.word("subject");
      if (this.peek()[1] === "go") {
        this.take(); c.kind = "go"; c.lo = Infinity;
        if (!this.knows("guide", this.peek()[1])) { this.role = "amount"; this.amount(c, "u"); this.role = "what"; }
        c.guide = this.word("guide"); c.place = this.named("place");
      } else {
        this.expect("."); c.channel = this.word("channel"); c.key = c.subject + "." + c.channel;
        this.role = "amount";
        c.op = this.take()[1];
        if (!"=+*".includes(c.op)) this.refuse(`'${c.op}' is not one of = + *`);
        this.amount(c, c.op === "*" ? "" : this.words.channel?.[c.channel] ?? "");
      }
    }
    if (this.knows("kernel", this.peek()[1])) { this.role = "curve"; this.kernel(c); }
    this.role = "only";
    while (!this.fault && this.peek()[0] === "word") this.tail(c);
    return c;
  }
  amount(c, unit) {
    const t = this.peek();
    if (t[0] === "word" && !this.lets[t[1]]) { if (this.knows("name", t[1])) c.named = this.take()[1]; else c.place = this.named("place"); return; }
    c.lo = c.hi = this.number(unit);
    if (this.peek()[0] === "range") { this.take(); c.hi = this.number(unit); }
  }
  kernel(c) {
    const name = c.kernel = this.word("kernel");
    this.expect("(");
    ARGS[name].forEach((u, i) => {
      if (this.fault || u.endsWith("?") && this.peek()[1] === ")") return;
      if (i) this.expect(",");
      const unit = u.replace("?", ""), v = this.number(unit);
      if (v < 0 || v === 0 && unit === "hz") this.refuse(`${name} cannot have ${v === 0 ? "0hz" : "a negative number"}`);
      c["ab"[i]] = unit === "ms" && name !== "hold" ? Math.max(v, 1e-5) : v;
    });
    this.expect(")");
  }
  tail(c) {
    const t = this.word("tail");
    if (t === "at" || t === "along" || t === "inside") c[t] = this.named("place");
    if (t === "after") c.after = this.number("ms");
    if (t === "every") { if (this.peek()[2] === "u") c.every_u = this.number("u"); else c.every = this.number("ms"); }
    if (t === "if") c.cond = this.named("state").join("/");
    if (t === "by") c.by = this.word("signal");
    if (t === "keep") c.keep = this.number("");
    if (t === "then") c.then = this.named("event");
    if (t === "outside") c.outside = this.number("u");
    if (t === "spread") c.spread = this.number("deg");
    if (t === "size") { c.size = [this.number("u")]; if (this.peek()[0] === "range") { this.take(); c.size.push(this.number("u")); } }
  }
}

// --- gogomotion_player.gd ------------------------------------------------------------------------------------------------
const VECTORS = ["pos", "vel", "aim"], ONES = ["stretch", "alpha", "gravity", "zoom", "time", "gap", "dist", "side", "rate"], SIGNED = ["accel", "travel", "turn", "stick", "climb"];
const WAYS = ["aim", "vel", "up", "down", "side", "hit", "normal", "stick", "rail", "ramp", "best", "behind"], BENDS = ["stick", "best", "rail"];

class Player {
  constructor() {
    Object.assign(this, { signals: {}, states: {}, where: null, base: {}, emitted: [], ground: 0, floorAt: null, gravity: 0, topSpeed: 0, clock: 0, life: 0, raised: () => {}, threw: () => {},
      listeners: {}, standing: [], scoresOf: {}, scores: [], effects: [], waiting: [], repeats: [], moving: {}, velocity: {}, home: {}, lastGravity: {}, was: O, queue: [], kept: [], given: {}, dice: 0, pace: 1 });
  }
  put(who, pos) { this.base[who + ".pos"] = pos; this.home[who] = pos; }
  push(who, v) { this.velocity[who] = v; }
  useBook(book) {
    this.listeners = {}; this.standing = []; this.scoresOf = {}; this.effects = []; this.waiting = []; this.repeats = []; this.given = {};
    for (const [id, parts] of Object.entries(book.sentences)) parts.forEach((part, n) => {
      for (const c of part.clauses ?? []) if (c.kind === "go" || c.kind === "set" && c.op === "=") this.given[c.kind === "go" ? c.subject + ".pos" : c.key] = true;
      if (part.lead === "score") this.scoresOf[id] = part.steps;
      if (part.lead === "on") (this.listeners[part.event[0]] ??= []).push([id, n, part.event.slice(1).join("/"), part.clauses]);
      if (["with", "while", "always"].includes(part.lead)) for (const c of part.clauses)
        this.standing.push({ c, id, lead: part.lead, watch: part.signal ?? part.state ?? "", on: false, fresh: false, age: 0, from: 0, level: 0, y: null, speed: 0, due: 0, last: O });
    });
  }
  play(id, wait = 0) { if (this.scoresOf[id]) this.scores.push({ steps: this.scoresOf[id], next: 0, left: wait }); }
  send(event, detail = "", late = 0, keep = 0) { this.queue.push({ event, detail, late, keep }); }
  answer() {
    if (!this.queue.length) return;
    let guard = 100;
    while (this.queue.length && guard-- > 0) this.handle(this.queue.shift());
    this.readSpeed(0); this.runStanding(0, 0);
  }
  hasState(name) {
    if (name === "air") return this.isUp("actor");
    if (name === "rising" || name === "falling") return this.isUp("actor") && (this.velocityOf("actor")[1] > 0) === (name === "rising");
    if (name === "ground") return !this.isUp("actor");
    if (this.scores.some(s => s.now === name)) return true;
    const m = this.moving.actor;
    return !!this.states[name] || !!m && m.event === name && !m.done;
  }
  sets(key) { return !!this.given[key]; }
  walks(who) { return ["walk", "coast", "glide"].includes(this.moving[who]?.kind) && !this.isUp(who); }
  hears(event, detail) { return (this.listeners[event] ?? []).some(l => l[2] === detail); }
  blocked(who, pos, normal) {
    this.base[who + ".pos"] = pos;
    const off = v => sub(v, mul(normal, Math.min(0, dot(v, normal))));
    this.velocity[who] = off(this.velocityOf(who));
    if (this.moving[who]) this.moving[who].v = off(this.moving[who].v);
  }
  shift(who, by) { this.base[who + ".pos"] = add(this.base[who + ".pos"], by); if (this.moving[who]) this.moving[who].from = add(this.moving[who].from, by); }
  moves(who) { return !!this.moving[who] && !this.moving[who].done || this.waiting.some(w => w.c.kind === "go" && w.c.subject === who); }
  velocityOf(who) { return this.velocity[who] ?? O; }
  settle() { this.readSpeed(0); this.runStanding(0, 0); }

  step(dt) {
    while (dt > ENOUGH) {
      let part = dt;
      for (const e of this.effects) if (e.c.key === "world.time" && e.c.kernel === "hold" && e.c.a - e.age > ENOUGH) part = Math.min(part, e.c.a - e.age);
      this.stepOnce(part);
      dt -= part;
    }
  }
  stepOnce(dt) {
    this.clock += dt;
    this.pace = Math.max(0, this.value("world.time"));
    const motion = dt * this.pace;
    this.life += motion;
    this.runScores(motion); this.runMoves(motion); this.readSpeed(motion); this.runEffects(dt, motion); this.runWaiting(motion); this.runStanding(dt, motion); this.runRepeats(motion);
    for (const e of this.emitted) e.age += motion;
    this.emitted = this.emitted.filter(e => e.age < e.life - ENOUGH);
    for (const q of this.kept) { q.keep -= dt; if (q.keep > 0) this.queue.push(q); }
    this.kept = [];
    this.answer();
  }
  readSpeed(dt) {
    if (this.topSpeed <= 0) return;
    const v = this.velocityOf("actor"), l = level(v), top = this.topSpeed;
    this.signals.speed = Math.min(1, len(v) / top);
    this.signals.climb = clamp(v[1] / top, -1, 1);
    if (dt > ENOUGH) {
      this.signals.accel = clamp((len(l) - len(this.was)) / top / dt * 0.2, -1, 1);
      const angle = Math.atan2(cross(this.was, l)[1], dot(this.was, l));
      this.signals.turn = Math.min(len(l), len(this.was)) > 0.5 ? clamp(-angle / dt / Math.PI, -1, 1) : 0;
      this.was = l;
    }
  }
  value(key) { const p = this.parts(key); return typeof p[0] === "string" ? p[0] : mul(add(p[0], p[1]), p[2]); }
  parts(key) {
    const channel = key.split(".")[1], vector = VECTORS.includes(channel);
    let v = this.base[key] ?? (vector ? O : ONES.includes(channel) ? 1 : 0);
    if (typeof v === "string") return [v];
    let plus = vector ? O : 0, by = 1;
    for (const s of this.standing) {
      if (s.c.key !== key || s.y === null) continue;
      if (s.c.op === "=") v = lerp(v, s.y, s.level);
      if (s.c.op === "+") plus = add(plus, mul(s.y, s.level));
      if (s.c.op === "*") by *= lerpf(1, s.y, s.level);
    }
    for (const e of this.effects) {
      if (e.c.key !== key) continue;
      const k = share(e.c.kernel, e.age, e.c.a, e.c.b, e.dice);
      if (e.c.op === "=") v = lerp(returns(e.c.kernel) ? v : e.from, e.amount, k);
      if (e.c.op === "+") plus = add(plus, e.shaky ? mul([k, 0.7 * share(e.c.kernel, e.age, e.c.a, e.c.b, e.dice + 1), 0], e.amount) : mul(e.amount, k));
      if (e.c.op === "*") by *= lerpf(1, e.amount, k);
    }
    return [v, plus, by];
  }
  framed(centre) {
    this.base["cam.aim"] = centre;
    let c = add(add(this.value("cam.aim"), this.value("cam.pos")), mul(UP, this.value("cam.height")));
    for (const e of this.effects) if (e.pivot) { c = add(e.pivot, mul(sub(c, e.pivot), 1 / this.value("cam.zoom"))); break; }
    return c;
  }

  // events
  handle(q) {
    this.pace = Math.max(0, this.value("world.time"));
    const heard = (this.listeners[q.event] ?? []).filter(l => l[2] === "" || l[2] === q.detail);
    if ((q.keep ?? 0) > 0 && !this.canAnswer(heard)) { this.kept.push({ event: q.event, detail: q.detail, late: 0, keep: q.keep }); return; }
    this.raised(q.event, q.detail, this.clock - (this.pace > 0 ? q.late / this.pace : 0));
    const ready = heard.map(l => [l[0], l[3].filter(c => !c.cond || this.hasState(c.cond))]);
    for (const [id, clauses] of ready) for (const c of clauses) this.begin(id, c, q.late, q.event);
  }
  canAnswer(heard) {
    const moves = heard.flatMap(l => l[3].filter(c => c.kind === "go" || c.channel === "vel"));
    return !moves.length || moves.some(c => !c.cond || this.hasState(c.cond));
  }
  begin(id, c, late, event) {
    if (c.after > late + ENOUGH) { this.waiting.push({ id, c: { ...c, after: 0 }, left: c.after - late, event }); return; }
    late -= c.after;
    if (c.kind === "set") this.startSet(id, c, late, event);
    if (c.kind === "go") this.startGo(id, c, late, event);
    if (c.kind === "emit") {
      if (c.every > 0 || c.every_u > 0) this.repeats.push({ c, left: c.count > 0 ? c.count : -1, due: 0, event, last: this.value(c.subject + ".pos") });
      else this.emit(c, late, c.by ? this.signals[c.by] ?? 1 : 1);
    }
  }
  runScores(dt) {
    for (const s of [...this.scores]) {
      s.left -= dt;
      while (s.left <= ENOUGH) {
        if (s.next === s.steps.length) { this.scores.splice(this.scores.indexOf(s), 1); break; }
        const now = s.steps[s.next];
        s.now = now[0].join("/");
        this.send(now[0][0], now[0].slice(1).join("/"), Math.max(0, -s.left));
        s.left += now[1]; s.next++;
      }
    }
  }
  runWaiting(dt) {
    for (const w of [...this.waiting]) {
      w.left -= dt;
      if (w.left <= ENOUGH) { this.waiting.splice(this.waiting.indexOf(w), 1); this.begin(w.id, w.c, Math.max(0, -w.left), w.event); }
    }
  }

  // set
  startSet(id, c, late, event) {
    if (c.channel === "vel") { this.startVelocity(c, late, event); return; }
    let now = this.value(c.key);
    for (const e of [...this.effects]) {
      if (e.id !== id || e.c.key !== c.key) continue;
      if (!returns(e.c.kernel) && (e.c === c || e.age >= length(e.c.kernel, e.c.a, e.c.b))) this.base[c.key] = this.applied(e.c, this.base[c.key] ?? this.value(c.key), e.amount);
      this.effects.splice(this.effects.indexOf(e), 1);
    }
    const [, plus, by] = this.parts(c.key);
    if (by) now = sub(mul(now, 1 / by), plus); // what the others add and multiply comes on top again
    for (const s of this.standing) if (s.id === id && s.c.key === c.key) s.y = null;
    const amount = this.amount(c);
    if (c.kernel === "none") { this.base[c.key] = this.applied(c, this.base[c.key] ?? now, amount); return; }
    this.dice += 17;
    this.effects.push({ id, c, age: late, from: now, amount, dice: this.dice, shaky: VECTORS.includes(c.channel) && typeof amount === "number", pivot: c.at.length && c.channel === "zoom" ? this.place(c.at, c.subject) : null });
  }
  applied(c, v, amount) { return c.op === "+" ? add(v, amount) : c.op === "*" ? mul(v, amount) : amount; }
  runEffects(dt, motion) {
    for (const e of [...this.effects]) {
      e.age += e.c.subject === "cam" || e.c.channel === "time" ? dt : motion;
      if (e.age < length(e.c.kernel, e.c.a, e.c.b) - ENOUGH) continue;
      if (returns(e.c.kernel)) this.effects.splice(this.effects.indexOf(e), 1);
      else if (e.c.op === "=") { this.base[e.c.key] = e.amount; this.effects.splice(this.effects.indexOf(e), 1); }
    }
  }
  amount(c, from = null) {
    if (c.named) return c.named;
    if (c.place.length) {
      let there = this.place(c.place, c.subject);
      if (["yaw", "lean"].includes(c.channel) && !WAYS.includes(c.place[0])) there = sub(there, this.value(c.subject + ".pos"));
      if (c.channel === "yaw") {
        const now = from ?? this.base[c.key] ?? 0;
        return Math.hypot(there[0], there[2]) > 0.5 ? now + wrapf(Math.atan2(-there[2], there[0]) / RAD - now, -180, 180) : now;
      }
      if (c.channel === "lean") {
        const ahead = level(this.velocityOf(c.subject)), way = norm(len(ahead) > 0.5 ? ahead : this.place(["aim"], c.subject));
        return len(there) ? Math.atan2(dot(there, way), there[1]) / RAD : 0;
      }
      if (c.channel === "height") return there[1];
      if (VECTORS.includes(c.channel)) { if (!c.along.length) return there; const way = norm(this.place(c.along, c.subject)); return mul(way, dot(there, way)); }
      return there[0];
    }
    let size = c.lo;
    if (c.by) { const s = this.signals[c.by] ?? 0; size = c.lo !== c.hi ? lerpf(c.lo, c.hi, s) : c.lo * s; }
    return c.along.length && VECTORS.includes(c.channel) ? mul(norm(this.place(c.along, c.subject)), size) : size;
  }

  // with, while, always
  runStanding(dt, motion) {
    for (const s of this.standing) {
      const c = s.c, d = c.subject === "cam" ? dt : motion;
      let on = s.lead !== "while" || this.hasState(s.watch);
      if (c.cond && !this.hasState(c.cond)) on = false;
      if (on !== s.on) {
        s.on = s.fresh = on; s.age = 0; s.from = s.level;
        if (s.shown) { const i = this.emitted.indexOf(s.shown); if (i >= 0) this.emitted.splice(i, 1); s.shown.gone = this.life; s.shown = null; }
        const m = this.moving[c.subject];
        if (on && c.kind === "go") this.startGo(s.id, c, 0, "");
        else if (c.kind === "go" && m && m.c === c) { m.done = true; m.falls = this.gravity; }
        s.due = 0;
      } else s.age += d;
      if (c.kind === "emit") this.standEmit(s, d);
      if (c.kind === "set") this.standSet(s, d);
    }
  }
  standSet(s, d) {
    const c = s.c;
    if (c.channel === "vel") { this.steer(s, d); return; }
    const goal = s.on ? 1 : 0;
    if (s.lead !== "while") s.level = goal;
    else if (c.kernel === "follow") s.level = lerpf(s.level, goal, 1 - Math.exp(-d / c.a));
    else s.level = lerpf(s.from, goal, returns(c.kernel) ? 1 : share(c.kernel, s.age, c.a, c.b));
    if (!s.on && s.level < 0.001) { s.y = null; return; }
    let x = c.place.length ? this.amount(c, s.y) : this.ranged(s);
    if (c.along.length && !c.place.length && VECTORS.includes(c.channel)) x = mul(norm(this.place(c.along, c.subject)), x);
    if (c.kernel === "shake") {
      const size = isV(x) ? len(x) : x, t = [tremble(this.clock * c.a, 1), 0.7 * tremble(this.clock * c.a, 2), 0];
      s.y = VECTORS.includes(c.channel) ? mul(t, size) : t[0] * size;
    } else if (s.y === null || c.kernel === "none" || (s.lead === "while" && c.kernel !== "follow")) s.y = c.outside > 0 ? this.heldBack(c, s.y === null ? this.base[c.key] ?? mul(x, 0) : s.y, x) : x;
    else if (c.kernel === "follow") s.y = lerp(s.y, this.heldBack(c, s.y, x), 1 - Math.exp(-d / c.a));
    else if (c.kernel === "spring") {
      const w = TAU * c.a;
      for (let i = 0; i < 4; i++) { s.speed += (w * w * (x - s.y) - 2 * c.b * w * s.speed) * d / 4; s.y += s.speed * d / 4; }
    }
    if (c.inside.length && VECTORS.includes(c.channel) && this.where) { const kept = this.where(["inside", ...c.inside], s.y); if (isV(kept)) s.y = kept; }
  }
  steer(s, d) {
    const c = s.c, who = c.subject;
    let m = this.moving[who];
    if (!s.on || d <= 0 || !["walk", "fly", "coast", c.cond === "rope" ? "round" : ""].includes(m?.kind ?? "walk")) return;
    const way = norm(this.place(c.along.length ? c.along : ["stick"], who));
    if (m?.kind === "round" && dot(m.v, way) >= this.ranged(s)) return;
    const v = m ? m.v : this.velocityOf(who), k = c.kernel === "follow" ? 1 - Math.exp(-d / c.a) : 1, now = level(v);
    if (m?.kind === "coast" && c.op === "=") { if (this.ranged(s) <= len(now)) return; m = null; }
    if (!m && c.op === "+") return;
    if (!m) m = this.walk(who, c, now);
    m.v = add(c.op === "+" ? add(now, mul(way, (this.ranged(s) - dot(now, way)) * k)) : lerp(now, mul(way, this.ranged(s)), k), mul(UP, v[1]));
  }
  walk(who, c, v) { return this.moving[who] = { id: "", c, event: "", age: 0, from: this.base[who + ".pos"], v, g: 0, kind: "walk", ends: FOREVER, done: false }; }
  isDriven(who) { return this.standing.some(s => (s.on || s.c.cond === "ground") && s.c.channel === "vel" && s.c.subject === who && s.c.op === "="); }
  heldBack(c, y, goal) {
    if (c.outside <= 0) return goal;
    if (c.at.length === 1 && c.at[0] === "home") y = this.base[c.key] ?? mul(goal, 0);
    const gap = sub(goal, y), far = isV(gap) ? len(gap) : Math.abs(gap);
    return far <= c.outside ? y : sub(goal, mul(gap, c.outside / far));
  }
  ranged(s) {
    const c = s.c;
    if (s.lead !== "with") return c.lo;
    const x = this.signals[s.watch] ?? 0;
    if (!SIGNED.includes(s.watch) || c.lo === c.hi) return lerpf(c.lo, c.hi, x);
    const middle = c.op === "*" ? 1 : 0;
    return x >= 0 ? lerpf(middle, c.hi, x) : lerpf(middle, c.lo, -x);
  }

  // go
  startGo(id, c, late, event) {
    const s = c.subject;
    this.rewind(s, late);
    late *= Math.max(0, this.value("world.time"));
    const pos = this.moving[s] ? this.base[s + ".pos"] : this.value(s + ".pos");
    this.base[s + ".pos"] ??= pos;
    const old = this.moving[s], v = mul(this.velocityOf(s), c.keep);
    const m = { id, c, event, age: 0, from: pos, v, g: 0, kind: "path", ends: length(c.kernel, c.a, c.b), done: false };
    m.to = c.guide === "to" ? this.reach(c.place, s) : O;
    m.had = Math.hypot(this.velocityOf(s)[0], this.velocityOf(s)[2]);
    m.dir = c.guide === "along" ? norm(this.place(c.place, s)) : O;
    if (c.guide === "over") {
      const n = norm(this.place(["normal"], s));
      m.kind = "slide"; m.v = sub(v, mul(n, dot(v, n)));
      m.ends = old && ["path", "slide"].includes(old.kind) ? old.ends - old.age : FOREVER;
      if (c.place[0] === "wall") m.v = level(m.v);
      if (c.place[0] === "rail") m.v = mul(norm(this.place(["rail"], s)), len(v));
    } else if (c.guide === "round") {
      m.to = this.place(c.place, s); m.kind = "round";
      if (c.kernel === "fall" || c.lo === Infinity) { m.ends = FOREVER; m.g = c.kernel === "fall" ? c.a : 0; } else m.kind = "orbit";
    } else if (c.kernel === "fall") {
      m.kind = "fly"; m.g = c.a; m.ends = FOREVER;
      if (c.guide === "to" && c.lo === Infinity) m.v = O;
      else if (c.guide === "to") {
        const up = Math.sqrt(2 * c.lo / c.a), down = Math.sqrt(2 * Math.max(0, c.lo + pos[1] - m.to[1]) / c.a);
        m.v = add(mul(level(sub(m.to, pos)), 1 / (up + down)), mul(UP, c.a * up));
      } else if (c.lo !== Infinity) {
        const height = c.by ? lerpf(c.lo, c.hi, this.signals[c.by] ?? 0) : c.lo, has = dot(v, m.dir);
        m.v = add(sub(v, mul(m.dir, has)), mul(m.dir, Math.sqrt(2 * c.a * height) + Math.max(0, has)));
      }
    }
    this.moving[s] = m;
    if (m.kind === "fly") this.velocity[s] = m.v;
    if (late > 0) this.runMove(s, m, late);
  }
  rewind(s, late) {
    const m = this.moving[s], key = s + ".pos";
    late *= this.pace;
    if (late <= 0 || !m || m.done) return;
    if (m.kind === "fly") {
      late = Math.min(late, m.age);
      const g = m.g * this.value(s + ".gravity");
      m.v = add(m.v, mul(UP, g * late));
      this.base[key] = sub(this.base[key], add(mul(m.v, late), mul(UP, -0.5 * g * late * late)));
      this.velocity[s] = m.v;
    } else this.base[key] = sub(this.base[key], mul(this.velocityOf(s), late));
  }
  startVelocity(c, late, event) {
    const s = c.subject;
    this.rewind(s, late);
    late *= Math.max(0, this.value("world.time"));
    const v = this.velocityOf(s), way = c.along.length ? norm(this.place(c.along, s)) : norm(v), part = mul(way, dot(v, way));
    const goal = add(sub(v, part), c.op === "*" ? mul(part, c.lo) : add(c.op === "+" ? part : O, mul(way, c.lo)));
    if (c.kernel === "none") {
      this.velocity[s] = goal;
      if (this.moving[s]) { this.moving[s].v = goal; if (late > 0) this.runMove(s, this.moving[s], late); } else this.walk(s, c, goal);
      return;
    }
    const m = this.moving[s] = { id: "", c, event, age: 0, from: this.base[s + ".pos"], v, was: v, to: goal, g: 0, kind: c.kernel === "follow" ? "coast" : "glide", ends: length(c.kernel, c.a, c.b), done: false };
    if (late > 0) this.runMove(s, m, late);
  }
  runMoves(dt) {
    for (const s of Object.keys(this.moving)) {
      const m = this.moving[s];
      if (m.done && m.kind === "fly" && !m.rests) m.rests = true;
      else if (m.done) {
        delete this.moving[s];
        if (m.kind === "glide") { this.runMove(s, this.walk(s, m.c, m.to), dt + m.age - m.ends); continue; }
        this.velocity[s] = O;
        if (this.isUp(s) && (m.falls ?? 0) > 0) this.runMove(s, this.moving[s] = this.falling(m), dt);
      } else this.runMove(s, m, dt);
    }
    if (this.hangs()) this.runMove("actor", this.moving.actor = this.falling({ id: "", kind: "walk", age: 0, from: this.base["actor.pos"], v: this.velocityOf("actor"), c: {}, falls: this.gravity }), dt);
  }
  hangs() { return this.gravity > 0 && this.floorAt && this.base["actor.pos"] && !this.moving.actor && !this.moves("actor") && this.isUp("actor") && !this.isCalled("actor"); }
  isCalled(who) {
    const coming = this.queue.map(q => [q.event, q.detail]);
    for (const s of this.scores) for (const one of s.steps.slice(s.next)) coming.push([one[0][0], one[0].slice(1).join("/")]);
    return coming.some(([e, d]) => (this.listeners[e] ?? []).some(l => (l[2] === "" || l[2] === d) && l[3].some(c => c.kind === "go" && c.subject === who)));
  }
  falling(m) { return { ...m, kind: "fly", v: ["slide", "walk"].includes(m.kind) ? m.v : O, g: m.falls, ends: FOREVER, done: false, rests: false, event: "", c: { ...m.c, then: [], guide: "along" } }; }
  runMove(s, m, dt) {
    if (dt <= 0) return;
    const key = s + ".pos", c = m.c, was = this.base[key], used = m.kind !== "fly" ? Math.min(dt, m.ends - m.age) : dt, before = m.age;
    m.age += dt;
    switch (m.kind) {
      case "path": {
        const k = share(c.kernel, Math.min(m.age, m.ends), c.a, c.b);
        if (c.guide === "to") this.base[key] = lerp(m.from, m.to, k);
        else {
          if (BENDS.includes(c.place[0])) m.dir = norm(this.place(c.place, s));
          this.base[key] = add(was, mul(m.dir, c.lo * (k - share(c.kernel, before, c.a, c.b))));
        }
        if (this.fliesWith(s) > 0) m.falls = this.fliesWith(s);
        break;
      }
      case "slide": this.base[key] = add(was, mul(m.v, used)); break;
      case "walk": this.stepOn(s, key, m, used); if (m.kind === "fly") return; break;
      case "glide":
        for (let i = 0; i < 4; i++) { m.v = lerp(m.was, m.to, share(c.kernel, before + used * (i + 0.5) / 4, c.a, c.b)); this.base[key] = add(this.base[key], mul(m.v, used / 4)); }
        break;
      case "orbit": {
        const arm = sub(m.from, m.to), turned = c.lo * share(c.kernel, Math.min(m.age, m.ends), c.a, c.b) / Math.max(0.01, Math.hypot(arm[0], arm[2]));
        this.base[key] = add(m.to, apply(turn(UP, turned), arm));
        break;
      }
      case "coast": {
        const gone = Math.exp(-used / c.a);
        this.base[key] = add(add(was, mul(m.to, used)), mul(sub(m.v, m.to), c.a * (1 - gone)));
        m.v = add(m.to, mul(sub(m.v, m.to), gone));
        break;
      }
      case "round": this.swing(key, m, dt); break;
      case "fly": this.fly(s, key, m, dt); return;
    }
    if (used > 0) this.velocity[s] = m.kind !== "coast" ? mul(sub(this.base[key], was), 1 / used) : m.v;
    if (m.age >= m.ends - ENOUGH) { m.done = true; if (c.then.length) this.send(c.then[0], c.then.slice(1).join("/"), Math.max(0, m.age - m.ends)); }
  }
  floor(pos) { return this.floorAt ? this.floorAt(pos) : [this.ground, ""]; }
  stepOn(s, key, m, dt) {
    const was = this.base[key], under = this.floor(was), lift = under[0] > -Infinity ? clamp(under[0] - was[1], -0.6, 0.6) : 0;
    const next = add(was, mul(level(m.v), dt)), there = this.floor(add(next, mul(UP, lift)));
    const rise = there[0] - was[1] - lift, slope = 1.3 * Math.hypot(next[0] - was[0], next[2] - was[2]) + 0.03;
    if (there[0] > -Infinity && rise >= -slope && rise <= Math.max(slope, STEP_UP + 0.001)) { this.base[key] = [next[0], there[0], next[2]]; m.on = there[1]; return; }
    if (this.gravity <= 0 && !this.floorAt) { this.base[key] = next; return; }
    const v = this.velocityOf(s);
    this.base[key] = add(was, mul(v, dt));
    Object.assign(m, { kind: "fly", v, g: this.gravity, walks: true, c: { ...m.c, then: [], guide: "along" } });
    this.send("leave", m.on ?? "");
  }
  fly(s, key, m, dt) {
    const g = m.g * this.value(s + ".gravity"), p = this.base[key], to = m.c.guide === "to";
    const floorY = to ? m.to[1] : this.floor(add(p, mul(level(m.v), dt)))[0];
    let fall = dt, landed = false;
    const height = p[1] - floorY;
    if (height + m.v[1] * dt - 0.5 * g * dt * dt <= 0 && g > 0 && m.v[1] - g * dt < 0) {
      fall = Math.max(0, (m.v[1] + Math.sqrt(Math.max(0, m.v[1] * m.v[1] + 2 * g * height))) / g);
      landed = fall <= dt + ENOUGH; fall = Math.min(fall, dt);
    }
    this.base[key] = add(add(p, mul(m.v, fall)), mul(UP, -0.5 * g * fall * fall));
    if (to && m.c.lo === Infinity && m.from[1] > m.to[1]) {
      const k = clamp((m.from[1] - this.base[key][1]) / (m.from[1] - m.to[1]), 0, 1);
      this.base[key] = [lerpf(m.from[0], m.to[0], k), this.base[key][1], lerpf(m.from[2], m.to[2], k)];
    }
    m.v = add(m.v, mul(UP, -g * fall));
    this.velocity[s] = m.v; m.falls = m.g;
    if (landed) {
      this.base[key] = [this.base[key][0], floorY, this.base[key][2]];
      this.velocity[s] = level(m.v);
      if (to && (m.had ?? 0) > 0) this.velocity[s] = mul(norm(this.velocity[s]), m.had);
      m.done = true;
      if ((this.isDriven(s) || m.walks) && !to) this.stepOn(s, key, this.walk(s, m.c, this.velocity[s]), Math.max(0, dt - fall));
      const then = m.c.then.length ? m.c.then : ["land"];
      this.send(then[0], then.slice(1).join("/"), dt - fall);
    }
  }
  swing(key, m, dt) {
    const long = len(sub(this.base[key], m.to)), h = dt / 4;
    for (let i = 0; i < 4; i++) {
      m.v = add(m.v, mul(UP, -m.g * h));
      const next = add(this.base[key], mul(m.v, h)), held = add(m.to, mul(norm(sub(next, m.to)), long));
      m.v = add(m.v, mul(sub(held, next), 1 / h));
      this.base[key] = held;
    }
  }
  fliesWith(s) { return this.isUp(s) ? this.lastGravity[s] ?? 0 : 0; }
  isUp(s) {
    const m = this.moving[s];
    if (m?.kind === "fly") this.lastGravity[s] = m.g;
    const pos = this.base[s + ".pos"] ?? O;
    return m?.kind !== "walk" && pos[1] > this.floor(pos)[0] + 0.001;
  }

  // emit
  emit(c, late, strength = 1, back = O, count = 0) {
    this.dice += 17;
    const e = { thing: c.thing, count: count || Math.max(1, c.count), at: add(back, c.at.length ? this.place(c.at, c.subject) : this.value(c.subject + ".pos")), dir: c.along.length ? norm(this.place(c.along, c.subject)) : O,
      spread: c.spread, size: c.size, kernel: c.kernel, a: c.a, b: c.b, age: late, life: c.kernel === "fall" ? 0.5 : c.kernel === "none" ? 0.3 : length(c.kernel, c.a, c.b), dice: this.dice, strength, vel: this.velocityOf(c.subject),
      place: c.at[0] ?? "", stretch: this.value(c.subject + ".stretch"), lean: this.value(c.subject + ".lean"), born: this.life - late, gone: Infinity };
    this.emitted.push(e); this.threw(e);
    return e;
  }
  runRepeats(dt) {
    for (const r of [...this.repeats]) {
      const m = this.moving[r.c.subject];
      if (r.left === 0 || r.left < 0 && !(m && m.event === r.event && !m.done)) this.repeats.splice(this.repeats.indexOf(r), 1);
      else this.repeat(r, r.c, dt, 1);
    }
  }
  repeat(r, c, dt, strength) {
    const pos = this.value(c.subject + ".pos"), gap = sub(r.last, pos), way = norm(gap);
    r.due -= c.every > 0 ? dt : len(gap);
    r.last = pos;
    const one = (r.left ?? -1) > 0 ? 1 : 0;
    while (r.due <= ENOUGH && (r.left ?? -1) !== 0) {
      const over = Math.max(0, -r.due);
      if (c.every > 0) this.emit(c, over, strength, O, one); else this.emit(c, 0, strength, mul(way, over), one);
      r.due += c.every > 0 ? c.every : c.every_u;
      if ((r.left ?? -1) > 0) r.left--;
    }
  }
  standEmit(s, d) {
    const c = s.c, strength = c.by || s.lead === "with" ? this.signals[c.by || s.watch] ?? 0 : 1;
    if (!s.on || strength < 0.05) s.last = this.value(c.subject + ".pos");
    else if (c.every > 0 || c.every_u > 0) this.repeat(s, c, d, strength);
    else if (s.fresh) { s.fresh = false; const e = this.emit(c, 0, strength); if (s.lead === "while" && c.kernel === "none") { s.shown = e; e.life = FOREVER; } }
    else if (s.shown) s.shown.at = c.at.length ? this.place(c.at, c.subject) : this.value(c.subject + ".pos");
  }

  // places
  reach(words, who) { const t = this.where ? this.where(["touching", ...words], who) : null; return isV(t) ? t : this.place(words, who); }
  place(words, who) {
    if (!words.length) return O;
    switch (words[0]) {
      case "up": return UP;
      case "down": return [0, -1, 0];
      case "vel": return this.velocityOf(who);
      case "home": return this.home[who] ?? O;
      case "start": return this.moving[who] ? this.moving[who].from : this.base[who + ".pos"] ?? O;
      case "feet": case "ground": case "end": return this.base[who + ".pos"] ?? O;
      case "last": if (this.base[words[1] + ".pos"]) return this.value(words[1] + ".pos"); break;
      case "toward": case "behind": return level(sub(this.place([words[2]], who), this.place([words[1]], who)));
    }
    if (this.base[words[0] + ".pos"]) return this.value(words[0] + ".pos");
    const there = this.where ? this.where(words, who) : null;
    return isV(there) ? there : O;
  }
}

// --- what Godot's physics does for gogomotion.gd: boxes, a sweep and a ray ------------------------------------------------
const boxOf = b => ({ at: b.at, axes: b.turn ? turn({ x: RIGHT, y: UP, z: BACK }[b.turn[0]], b.turn[1] * RAD) : ID, half: mul(b.size, 0.5), name: b.name ?? "" });
const SOLID = { half: [0.48, 0.33, 0.48], up: 0.65 }; // of the body: it begins 0.32 above the feet

/** When does a moving box touch another? Both are separate as long as some direction shows a gap between them. */
function sweep(at, half, motion, b) {
  const d = sub(b.at, at), ways = [...ID, ...b.axes];
  for (const p of ID) for (const q of b.axes) { const w = cross(p, q); if (len(w) > 1e-6) ways.push(norm(w)); }
  let enter = -Infinity, leave = Infinity, normal = null;
  for (const w of ways) {
    const r = Math.abs(w[0]) * half[0] + Math.abs(w[1]) * half[1] + Math.abs(w[2]) * half[2] + b.axes.reduce((n, x, i) => n + Math.abs(dot(x, w)) * b.half[i], 0);
    const gap = dot(d, w), v = dot(motion, w);
    if (Math.abs(v) < 1e-12) { if (Math.abs(gap) >= r) return null; continue; }
    const t = [(gap - r) / v, (gap + r) / v].sort((x, y) => x - y);
    if (t[0] > enter) { enter = t[0]; normal = mul(w, -Math.sign(v)); }
    leave = Math.min(leave, t[1]);
  }
  return normal && enter < leave && enter <= 1 && leave > 0 && enter > -0.5 ? { t: Math.max(0, enter), normal } : null;
}
function ray(from, to, b) {
  const d = sub(from, b.at), way = sub(to, from);
  let enter = -Infinity, leave = Infinity, normal = null;
  for (let i = 0; i < 3; i++) {
    const p = dot(d, b.axes[i]), v = dot(way, b.axes[i]);
    if (Math.abs(v) < 1e-12) { if (Math.abs(p) > b.half[i]) return null; continue; }
    const t = [(-b.half[i] - p) / v, (b.half[i] - p) / v].sort((x, y) => x - y);
    if (t[0] > enter) { enter = t[0]; normal = mul(b.axes[i], -Math.sign(v)); }
    leave = Math.min(leave, t[1]);
  }
  return normal && enter <= leave && enter >= 0 && enter <= 1 ? { t: enter, normal } : null;
}

// --- gogomotion.gd: a body in its world ----------------------------------------------------------------------------------
class Scene {
  constructor(spec, book) {
    this.spec = spec;
    this.boxes = (spec.boxes ?? []).map(boxOf);
    this.opt = { gravity: 74, top_speed: 24, pitch: 14, yaw: 0, away: 22, above: 1.6, look: [0, 0, 0], follows: false, fov: 30, ...spec.motion };
    this.aim = spec.aim ?? RIGHT; this.wall = O; this.thingsWall = O; this.under = null; this.step = null; this.met = null; this.metLast = null; this.metWhen = -1; this.touchedAt = O;
    const p = this.player = new Player();
    p.where = (w, about) => this.where(w, about);
    p.gravity = this.opt.gravity; p.topSpeed = this.opt.top_speed;
    p.floorAt = pos => this.floorAt(pos);
    p.put("actor", spec.start ?? O);
    this.solid = p.base["actor.pos"];
    if (spec.target) p.put("target", spec.target);
    p.useBook(book);
    p.settle();
  }
  move(motion) { // like move_and_collide: as far as it goes
    const at = add(this.solid, [0, SOLID.up, 0]);
    let first = null, what = null;
    for (const b of this.boxes) { const h = sweep(at, SOLID.half, motion, b); if (h && (!first || h.t < first.t)) { first = h; what = b; } }
    if (!first) { this.solid = add(this.solid, motion); return null; }
    const t = Math.max(0, first.t - 0.0004 / Math.max(len(motion), 1e-9));
    this.solid = add(this.solid, mul(motion, t));
    const n = first.normal, c = add(this.solid, [0, SOLID.up, 0]), edge = Math.abs(n[0]) * SOLID.half[0] + Math.abs(n[1]) * SOLID.half[1] + Math.abs(n[2]) * SOLID.half[2];
    return { normal: n, rest: mul(motion, 1 - t), at: sub(c, mul(n, edge)), what };
  }
  test(motion, from = this.solid) { return this.boxes.some(b => sweep(add(from, [0, SOLID.up, 0]), SOLID.half.map(h => h + 0.001), motion, b)); } // Godot keeps 0.001 clear
  tick(dt) {
    const n = Math.max(1, Math.ceil(dt * 120 - 0.01));
    for (let i = 0; i < n; i++) { this.under = null; this.player.step(dt / n); this.collide(dt / n); this.player.answer(); this.each?.(); }
  }
  collide(dt) {
    const p = this.player;
    let motion = sub(p.base["actor.pos"], this.solid), late = 0;
    const far = len(motion), was = this.wall, STEEP = 0.7;
    this.wall = O;
    if (this.step && !this.onEdge(p.base["actor.pos"])) this.step = null;
    for (let i = 0; i < 4; i++) {
      const hit = len(motion) > 1e-5 ? this.move(motion) : null;
      if (!hit) break;
      const n = hit.normal;
      if (Math.abs(n[1]) < STEEP && p.walks("actor") && this.climb(hit)) { motion = hit.rest; continue; }
      if (Math.abs(n[1]) < STEEP && !len(this.wall)) { this.wall = norm(level(n)); this.met = hit.what; this.wallName = hit.what.name || "wall"; this.touchedAt = hit.at; late = dt * len(hit.rest) / far; }
      else if (Math.abs(n[1]) >= STEEP && p.hasState("air") && this.passCorner(hit.rest)) { motion = hit.rest; continue; }
      else if (n[1] <= -STEEP) p.blocked("actor", this.solid, [0, -1, 0]);
      motion = sub(hit.rest, mul(n, dot(hit.rest, n)));
    }
    if (!len(this.wall) && len(was) && this.test(mul(was, -0.06))) this.wall = was;
    else if (len(this.wall)) {
      if (!len(was) || dot(was, this.wall) < 0.5) {
        this.thingsWall = this.wall;
        if (this.met !== this.metLast || p.clock - this.metWhen > 0.08) p.send("touch", this.wallName, late);
        this.metLast = this.met; this.metWhen = p.clock;
        p.answer();
      }
      if (dot(p.velocityOf("actor"), this.wall) < 0.01) p.blocked("actor", this.solid, this.wall);
      else { this.move(sub(p.base["actor.pos"], this.solid)); this.wall = O; }
    }
    const up = p.hasState("air");
    if (len(was) && !len(this.wall)) p.send("leave", this.wallName);
    p.states.wall = !!len(this.wall) && up;
    for (const name of ["ramp", "rail"]) p.states[name] = !up && this.under?.name === name;
  }
  climb(hit) { // onto a step: no higher than STEP_UP, with room above it
    if (hit.what.name && this.player.hears("touch", hit.what.name)) return false;
    const way = mul(norm(level(hit.normal)), -1), pos = this.player.base["actor.pos"], far = dot(sub(hit.at, pos), way), at = add(hit.at, mul(way, 0.02));
    const top = this.rayDown([at[0], pos[1], at[2]]);
    if (!top || top.y < pos[1] + 0.001) return false;
    const up = [0, top.y - pos[1], 0];
    if (this.test(up) || this.test(mul(way, 0.02), add(this.solid, up))) return false;
    this.solid = add(this.solid, up);
    this.player.shift("actor", up);
    this.step = { at, way, far: far + 0.05 };
    return true;
  }
  onEdge(pos) { const ahead = dot(sub(this.step.at, pos), this.step.way); return ahead > 0 && ahead < this.step.far; }
  passCorner(motion) {
    for (const far of [0.05, 0.1, 0.2, 0.3]) for (const way of [RIGHT, [-1, 0, 0], BACK, [0, 0, -1]]) {
      const aside = mul(way, far);
      if (!this.test(aside) && !this.test(motion, add(this.solid, aside))) { this.solid = add(this.solid, aside); this.player.shift("actor", aside); return true; }
    }
    return false;
  }
  rayDown(pos) {
    let best = null;
    for (const b of this.boxes) { const h = ray(add(pos, [0, STEP_UP + 0.001, 0]), add(pos, [0, -80, 0]), b); if (h && (!best || h.t < best.t)) best = { ...h, b }; }
    return best && best.normal[1] >= 0.7 ? { y: pos[1] + STEP_UP + 0.001 - (80 + STEP_UP + 0.001) * best.t, normal: best.normal, name: best.b.name || "floor", what: best.b } : null;
  }
  floorAt(pos) {
    let found = this.rayDown(pos);
    if (this.step && this.onEdge(pos)) {
      const edge = this.rayDown(add(pos, mul(this.step.way, dot(sub(this.step.at, pos), this.step.way))));
      if (edge && Math.abs(pos[1] - edge.y) < 0.12) found = edge;
    }
    if (!found || pos[1] - found.y > 0.35) for (const off of [[0.45, 0, 0], [-0.45, 0, 0], [0, 0, 0.45], [0, 0, -0.45]]) {
      const edge = this.rayDown(add(pos, off));
      if (edge && edge.y > (found?.y ?? -Infinity) && Math.abs(pos[1] - edge.y) < 0.12) found = edge;
    }
    if (!found) return [-Infinity, ""];
    this.under = found;
    return [found.y, found.name];
  }
  where(w, about) {
    const mine = this.spec.places?.[w[0]], p = this.player;
    if (w[0] === "inside") { const room = this.spec.places?.[w[1]]; return room?.size ? about.map((x, i) => clamp(x, room.at[i], room.at[i] + room.size[i])) : null; }
    if (isV(mine)) return mine;
    const here = p.base["actor.pos"] ?? O, target = p.base["target.pos"];
    switch (w[0]) {
      case "aim": case "stick": case "hit": return this.aim;
      case "side": return norm(level(this.eye?.basis[0] ?? RIGHT));
      case "normal": return len(this.wall) ? this.wall : p.hasState("air") && len(this.thingsWall) ? this.thingsWall : this.under?.normal ?? UP;
      case "contact": return len(this.wall) ? this.touchedAt : target ? add(sub(target, mul(this.aim, 0.855)), [0, 0.6, 0]) : add(add(here, mul(this.aim, 0.5)), [0, 0.6, 0]);
      case "touching": return w[1] === "target" && target ? sub(target, mul(this.aim, 1.355)) : null;
      case "rail": { const way = this.under?.what.axes[0]; return way ? mul(way, dot(way, p.velocityOf("actor")) >= 0 ? 1 : -1) : null; }
    }
    return null;
  }
  /** gogomotion_things.gd: turned, leaning, stretched, and standing on the floor. The origin is the middle of the body. */
  pose() {
    const p = this.player, stands = !p.hasState("air"), up = stands ? this.under?.normal ?? UP : UP;
    const s = p.value("actor.stretch"), spin = p.value("actor.spin") * RAD, high = 1 / s;
    const ahead = p.sets("actor.yaw") ? turn(UP, p.value("actor.yaw") * RAD) : heading(this.aim);
    const b = times(times(ahead, turn(RIGHT, p.value("actor.roll") * RAD)), turn(BACK, -p.value("actor.lean") * RAD - spin));
    const rise = stands ? 0.5 * (Math.abs(Math.sin(spin)) * s + Math.abs(Math.cos(spin)) * high) : 0.5;
    return { basis: scaled(b, [s, high, 1]), at: add(add(this.solid, sub(p.value("actor.pos"), p.base["actor.pos"])), mul(up, rise)) };
  }
  camera() {
    const p = this.player, o = this.opt;
    let centre = add(o.look, mul(UP, o.above));
    if (o.follows && !p.sets("cam.pos")) centre = add(centre, p.value("actor.pos"));
    const middle = p.framed(centre), e = [(-o.pitch - p.value("cam.pitch")) * RAD, (o.yaw + p.value("cam.yaw")) * RAD, p.value("cam.roll") * RAD];
    const basis = times(times(turn(UP, e[1]), turn(RIGHT, e[0])), turn(BACK, e[2]));
    return this.eye = { basis, at: add(middle, mul(basis[2], o.away * p.value("cam.dist"))), fov: 2 * Math.atan(Math.tan(o.fov * RAD / 2) / p.value("cam.zoom")), middle };
  }
}

/** Plays a scene from beginning to end. A sample every 1/120 s: where everything is, and every value asked for. */
function run(spec, book, keys = []) {
  const scene = new Scene(spec, book), p = scene.player, events = [], thrown = [], samples = [];
  const acts = [...(spec.acts ?? [])].sort((a, b) => a[0] - b[0]);
  p.raised = (event, detail, t) => events.push({ t: Math.max(0, t), event, detail, at: p.base["actor.pos"] });
  p.threw = e => thrown.push(e);
  const sample = () => samples.push({ t: p.clock, life: p.life, pace: Math.max(0, p.value("world.time")), pos: p.value("actor.pos"), vel: p.velocityOf("actor"), pose: scene.pose(), eye: scene.camera(), up: p.hasState("air"), wall: scene.wall, kind: p.moving.actor?.kind ?? "",
    normal: scene.under?.normal ?? UP, flash: p.value("actor.flash"), trail: p.value("actor.trail"), blur: p.value("actor.blur"), alpha: p.value("actor.alpha"), gravity: p.moving.actor?.kind === "fly" ? p.moving.actor.g * p.value("actor.gravity") : 0,
    target: spec.target ? { at: p.value("target.pos"), stretch: p.value("target.stretch"), flash: p.value("target.flash") } : null, values: Object.fromEntries(keys.map(k => [k, p.value(k)])), signals: { ...p.signals }, aim: scene.aim, on: Object.keys(p.states).filter(k => p.states[k]) });
  scene.camera(); sample();
  scene.each = sample;
  const ticks = Math.round(spec.seconds * 60);
  for (let i = 0; i < ticks; i++) {
    while (acts.length && acts[0][0] <= i / 60 + 1e-6) {
      const [, what, a, b, c] = acts.shift();
      if (what === "send") p.send(a, b ?? "", 0, c ?? 0);
      if (what === "play") p.play(a);
      if (what === "signal") p.signals[a] = b;
      if (what === "state") p.states[a] = b;
      if (what === "aim") scene.aim = a;
      if (what === "push") p.push("actor", a);
      if (what === "put") p.base[a] = b;
    }
    scene.tick(1 / 60);
  }
  return { samples, events, thrown, boxes: scene.boxes, spec, seconds: spec.seconds };
}

/** The scene of an entry of the catalog, or of one of its "what if" variants, with everything it leaves unsaid. */
const VIEW = { away: 15.5, above: 1.75, pitch: 9, yaw: 0, look: [0, 0, 0], fov: 30, follows: false };
function stage(entry, way = {}) {
  const scene = { boxes: [{ at: [0, -0.5, 0], size: [80, 1, 8], floor: true }], start: O, aim: RIGHT, acts: [], ...entry.scene };
  const { cam, motion, add: more, swap = [], say, plus, n, t, plots, ...own } = way;
  const spec = { ...scene, ...own, motion: { ...VIEW, ...scene.cam, ...scene.motion, ...cam, ...motion }, plots: plots ?? entry.plots ?? [] };
  delete spec.cam;
  if (more) spec.boxes = [...spec.boxes, ...more];
  spec.say = say ?? entry.say;
  for (let i = 0; i < swap.length; i += 2) spec.say = spec.say.replace(swap[i], swap[i + 1]);
  if (plus) spec.say += "\n" + plus;
  return spec;
}

return { stage, Book, Player, Scene, run, share, length, tremble, returns, hash, NAMES, v: { add, sub, mul, dot, cross, len, norm, lerp, lerpf, clamp, turn, apply, times, scaled, level, UP, RIGHT, BACK, ID, RAD, TAU, heading, smoothstep } };
})();
if (typeof module !== "undefined") module.exports = Motion;
