// Plays every scene of the catalog, and every "what if" of it, in the browser's version of the library and compares it
// tick by tick with what Godot recorded:   node pages/parity.mjs <folder with recordings>
import fs from "fs"; import { createRequire } from "module";
import { ENTRIES } from "./catalog.mjs";
const here = new URL(".", import.meta.url).pathname, Motion = createRequire(import.meta.url)(here + "../site/motion.js"), { sub, len } = Motion.v;
const words = fs.readFileSync(here + "../addons/gogomotion/words.txt", "utf8");
export const LIMIT = 0.002;

/** All scenes that both can play: name, entry, spec, and the values the charts ask for. */
export const scenes = () => ENTRIES.filter(e => e.scene).flatMap(e => [null, ...(e.ways ?? [])].map((way, i) => {
  const spec = Motion.stage(e, way ?? {}), keys = [...new Set(["actor.stretch", "actor.flash", ...spec.plots.flatMap(p => p.k.map(k => k.replace(/^-?[\d.]+[*/]/, "").replace(/^(cam\.pos|target\.pos)\.[xyz]$/, "$1")).filter(k => /^(actor|cam|world|target|signal)\./.test(k)))])];
  return { ...spec, name: e.id + (i ? "-" + i : ""), title: way?.n ?? "", entry: e, keys };
}));

export function compare(spec, godot) {
  const book = new Motion.Book(words);
  if (!book.load(spec.say)) return { off: Infinity, what: book.errors.map(e => e.what).join("; ") };
  const run = Motion.run(spec, book, spec.keys.filter(k => !k.startsWith("signal.")));
  let off = 0, what = "";
  const note = (d, k, i) => { if (!(d <= off)) { off = d; what = `${k} at tick ${i}`; } };
  godot.rows.forEach((g, i) => {
    const j = run.samples[i * 2];
    if (!j) return;
    note(len(sub(g.pos, j.pos)), "place", i);
    note(len(sub(g.vel, j.vel)) / 60, "speed in one tick", i);
    g.pose.forEach((c, n) => note(len(sub(c, n < 3 ? j.pose.basis[n] : j.pose.at)), "pose", i));
    note(len(sub(g.eye, j.eye.at)), "camera", i); note(Math.abs(g.open - j.eye.fov), "opening", i);
    for (const k of spec.keys) {
      const x = g[k], y = k.startsWith("signal.") ? j.signals[k.slice(7)] ?? 0 : j.values[k];
      note(Array.isArray(x) ? len(sub(x, y)) : Math.abs(x - y) / Math.max(1, Math.abs(x)), k, i);
    }
  });
  return { off, what, run };
}

if (process.argv[1] === new URL(import.meta.url).pathname) {
  const dir = process.argv[2];
  let bad = 0, worst = 0;
  const all = scenes().filter(s => !s.shader);
  for (const s of all) {
    const file = `${dir}/${s.name}.json`;
    if (!fs.existsSync(file)) { console.log("no recording of", s.name); bad++; continue; }
    const r = compare(s, JSON.parse(fs.readFileSync(file)));
    worst = Math.max(worst, r.off);
    if (r.off > LIMIT) { bad++; console.log(`${s.name} ${s.title}: off by ${r.off.toFixed(5)}, ${r.what}`); }
  }
  console.log(`${all.length} scenes, ${bad} off by more than ${LIMIT}, the largest difference is ${worst.toFixed(5)}`);
  process.exit(bad ? 1 : 0);
}
