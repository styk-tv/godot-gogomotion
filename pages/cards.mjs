// The pictures of shared links, 1200 × 630, one for each page, and the icons:   node pages/cards.mjs [page …]
// With --store the same cards at 1920 × 1080 for the page in the Asset Store, into store/:   node pages/cards.mjs --store [page …]
// Run it after a change in pages/names.mjs, or of a film that is on a card. Needs Chrome and ffmpeg (CHROME and FFMPEG say where).
import fs from "fs"; import path from "path"; import { spawn } from "child_process";
import { PAGES } from "./names.mjs"; import { coloured, esc } from "./words.mjs";
const here = new URL(".", import.meta.url).pathname, site = path.resolve(here, "../site"), work = here + ".work/cards", store = process.argv.includes("--store");
const some = process.argv.slice(2).filter(a => a !== "--store"), high = store ? 675 : 630, scale = store ? 1.6 : 1;
const chrome = process.env.CHROME ?? "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome", ffmpeg = process.env.FFMPEG ?? "ffmpeg";
const run = (what, args) => new Promise((ok, no) => { let said = ""; const p = spawn(what, args, { stdio: ["ignore", "pipe", "pipe"] }); for (const s of [p.stdout, p.stderr]) s.on("data", d => { said += d; }); p.on("error", no); p.on("close", code => code ? no(Error(`${path.basename(what)} ended with ${code}\n${said}`)) : ok(said)); });
fs.mkdirSync(work, { recursive: true }); fs.mkdirSync(site + "/og", { recursive: true });

const MARK = '<path fill="#555b63" d="M0 14h10v10H0z"/><path fill="#959ca4" d="M7 8h12v12H7z"/><path fill="#ee7a17" d="M17 12h15v15H17z"/>', icon = (box, ground = "") => `<svg xmlns="http://www.w3.org/2000/svg" viewBox="${box}">${ground}${MARK}</svg>`;
const SETS = [["contact/vfx", "trace/afterimages", "dash/chained", "ground/motion_matching"], ["jump/pivot_jump", "parkour/wall_kick", "speed/radial_streaks", "camera/orbit_recenter"], ["framing/lock_on", "lens/directional_shake", "tell/direction_reach", "style/blueprint"]].flat();
const STYLES = ["painted_toon", "noir", "blueprint", "pop_art", "claymation", "retro_dither", "pixel_art", "jelly", "woodcut", "iridescent_chrome", "rubber_hose", "pbr_realism"].map(s => "style/" + s);
const speech = say => { if (!/^(on|always|use|while|with) /.test(say)) return esc(say); return coloured("card.x: " + say).replace(/^.*?:(<\/span>)?\s*/, ""); };

async function picture(file, p) {
  if (p.pic === "mosaic" || p.pic === "styles") return `<div class="grid">${(p.pic === "styles" ? STYLES : SETS).map(s => `<img src="file://${site}/thumbs/${s}.jpg">`).join("")}</div>`;
  if (!p.pic) return `<div class="drawn">${fs.readFileSync(site + "/algorithms.html", "utf8").match(/data-id="S1"[^]*?(<svg[^]*?<\/svg>)/)[1]}</div>`;
  if (p.pic.endsWith(".jpg")) return `<img class="plate${/G\d/.test(p.pic) ? " full" : ""}" src="file://${site}/${p.pic}">`;
  // the moment of the film that its small still shows
  const film = `${site}/films/${p.pic}.mp4`, still = `${work}/${file}.film.png`, small = async (from, to) => { await run(ffmpeg, ["-v", "error", "-y", "-i", from, "-vf", "scale=80:50,format=gray", "-f", "rawvideo", to]); return fs.readFileSync(to); };
  const want = await small(`${site}/thumbs/${p.pic}.jpg`, `${work}/${file}.want`), all = await small(film, `${work}/${file}.all`); let best = 0, least = Infinity;
  for (let i = 0; i < all.length / 4000; i++) { let d = 0; for (let k = 0; k < 4000; k++) d += (all[i * 4000 + k] - want[k]) ** 2; if (d < least) { least = d; best = i; } }
  await run(ffmpeg, ["-v", "error", "-y", "-i", film, "-vf", `select=eq(n\\,${best})`, "-frames:v", "1", still]);
  return `<img class="film" src="file://${still}">`;
}
const STYLE = `html, body { margin:0; background:#0A0B0D; } body { width:1200px; height:${high}px; position:relative; overflow:hidden; color:#F4F6F8; font-family:Archivo; }
img, .drawn { position:absolute; mix-blend-mode:lighten; } .plate { width:1240px; left:-20px; bottom:-34px; } .plate.full { width:1260px; left:-30px; bottom:-40px; opacity:.9; } .film { width:900px; right:-40px; bottom:-10px; -webkit-mask:linear-gradient(90deg, #0000, #000 30%); }
.drawn { left:560px; right:70px; bottom:70px; } .drawn svg { width:100%; } .grid { position:absolute; inset:0; display:grid; grid-template-columns:repeat(4, 1fr); gap:0; align-content:end; } .grid img { position:static; width:100%; height:${high / 4}px; object-fit:cover; display:block; mix-blend-mode:normal; }
.shade { position:absolute; inset:0; background:linear-gradient(#0A0B0D 8%, #0A0B0DE0 34%, #0A0B0D00 60%, #0A0B0D00 78%, #0A0B0DD0); } .whole .shade { background:linear-gradient(#0A0B0D 8%, #0A0B0DD8 36%, #0A0B0D00 62%, #0A0B0D00 70%, #0A0B0D 86%); } .under .shade { background:linear-gradient(#0A0B0D 25%, #0A0B0D00 25.2%, #0A0B0D00); }
.mark { position:absolute; left:60px; top:44px; display:flex; align-items:center; gap:16px; font:650 27px/1 Unbounded; letter-spacing:-.04em; } .mark svg { width:46px; height:46px; }  .mark i { font-style:normal; color:#959CA4; font-weight:500; }
h1 { position:absolute; left:58px; right:60px; top:112px; margin:0; font:700 66px/1.08 Unbounded; letter-spacing:-.055em; text-wrap:balance; } .say { position:absolute; left:60px; bottom:42px; font:500 27px/1.3 "JetBrains Mono"; color:#C9CDD2; white-space:pre; }
:root { --when:#F7B0CF; --what:#3B92F0; --curve:#EE7A17; --trace:#EE7A17; --only:#10A98A; --edge:#3a4048; --line:#8A9199; }`;
const colours = fs.readFileSync(site + "/site.css", "utf8").match(/\.w-[^\n]*/g).join("\n"), faces = fs.readFileSync(site + "/site.css", "utf8").match(/@font-face[^}]*}/g).join("\n").replace(/url\(["']?/g, m => `${m}file://${site}/`);

async function shoot(name, html, w, h) {
  const page = `${work}/${name}.html`, png = `${work}/${name}.png`; fs.writeFileSync(page, html);
  // the window of a headless Chrome is a little higher than what it shows: take more and cut
  await run(chrome, ["--headless=new", "--disable-gpu", "--hide-scrollbars", "--no-first-run", "--allow-file-access-from-files", `--user-data-dir=${work}/chrome-${name}`, `--force-device-scale-factor=${scale}`, "--default-background-color=00000000", "--virtual-time-budget=4000", `--window-size=${Math.max(w, 600)},${h + 200}`, `--screenshot=${png}`, "file://" + page]);
  fs.rmSync(`${work}/chrome-${name}`, { recursive: true, force: true, maxRetries: 5 });
  return png;
}
const list = Object.entries(PAGES).filter(([f]) => !some.length || some.some(s => f === s || f === s + ".html"));
const jobs = list.map(([file, p]) => async () => {
  const name = file.replace(".html", ""), many = p.pic === "mosaic" || p.pic === "styles";
  const png = await shoot(name, `<!doctype html><meta charset="utf-8"><style>${faces}\n${STYLE}\n${colours}</style><body class="${many ? "under" : /G\d/.test(p.pic) ? "whole" : ""}">${await picture(name, p)}<div class="shade"></div><div class="mark">${icon("0 4 32 26")}<span><i>godot-</i>gogomotion</span></div><h1${many ? ' style="top:104px;font-size:42px"' : ""}>${esc(p.big)}</h1>${many ? "" : `<div class="say">${speech(p.say)}</div>`}`, 1200, high);
  if (store) await run(ffmpeg, ["-v", "error", "-y", "-i", png, "-vf", "crop=1920:1080:0:0", "-quality", "90", `${here}../store/${name}.webp`]);
  else await run(ffmpeg, ["-v", "error", "-y", "-i", png, "-vf", "crop=1200:630:0:0,format=yuvj444p", "-q:v", "3", `${site}/og/${name}.jpg`]);
});
if (!some.length && !store) jobs.push(async () => {
  fs.writeFileSync(site + "/favicon.svg", icon("0 0 32 32") + "\n");
  const big = await shoot("touch", `<!doctype html><style>html, body { margin:0; background:#0A0B0D; } svg { display:block; width:180px; height:180px; }</style>${icon("-5 -3.500 42 42")}`, 180, 180), small = await shoot("icon", `<!doctype html><style>html, body { margin:0; background:transparent; } svg { display:block; width:48px; height:48px; }</style>${icon("0 1.500 32 32")}`, 48, 48);
  await run(ffmpeg, ["-v", "error", "-y", "-i", big, "-vf", "crop=180:180:0:0", site + "/apple-touch-icon.png"]);
  await run(ffmpeg, ["-v", "error", "-y", "-i", small, "-vf", "crop=48:48:0:0,format=bgra", "-c:v", "bmp", site + "/favicon.ico"]);
});
await Promise.all(Array.from({ length: 4 }, async () => { while (jobs.length) await jobs.shift()(); }));
console.log(list.length, "cards made");
