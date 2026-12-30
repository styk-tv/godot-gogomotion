// Makes site/ from the library itself:   node pages/make.mjs [--texts | --no-films] [name …]
//   1. plays every scene of pages/catalog.mjs in Godot and writes down each tick,
//   2. films them twice, for the dark and the light theme (small windows open for a minute), and joins exposures to a still,
//   3. compares the recordings with site/motion.js, tick by tick,
//   4. writes the pages.
// --no-films leaves 2 out, --texts leaves 1 and 2 out. With names only those scenes are played.
// Needs Node 20, Godot 4.8 and ffmpeg. GODOT and FFMPEG say where they are, if not on the path.
import { spawn, spawnSync } from "child_process"; import fs from "fs"; import path from "path";
import { scenes } from "./parity.mjs";
const here = path.dirname(new URL(import.meta.url).pathname), root = path.dirname(here), work = here + "/.work", plates = root + "/site/plates";
const mac = "/Applications/Godot.app/Contents/MacOS/Godot", godot = process.env.GODOT ?? (fs.existsSync(mac) ? mac : "godot"), ffmpeg = process.env.FFMPEG ?? "ffmpeg";
const flags = process.argv.slice(2).filter(a => a.startsWith("--")), names = process.argv.slice(2).filter(a => !a.startsWith("--"));
const start = (what, args) => new Promise((ok, no) => { let said = ""; const p = spawn(what, args, { stdio: ["ignore", "pipe", "pipe"] }); p.on("error", no); for (const s of [p.stdout, p.stderr]) s.on("data", d => { said += d; }); const late = setTimeout(() => p.kill(), 180000); p.on("close", (code, signal) => { clearTimeout(late); code || signal ? no(Error(`${what} ended with ${code ?? "no answer after three minutes"}\n${said.slice(-1500)}`)) : ok(said); }); });
const many = async (list, n, job) => { const rest = [...list]; await Promise.all(Array.from({ length: n }, async () => { while (rest.length) await job(rest.shift()); })); };

fs.mkdirSync(work + "/ticks", { recursive: true }); fs.mkdirSync(plates + "/light", { recursive: true });
const all = scenes(), list = work + "/scenes.json", play = (extra, films, some, theme = "dark") => start(godot, [...extra, "--fixed-fps", "60", "--path", root, "--script", here + "/record.gd", "--", list, films || "-", work + "/ticks", films ? ffmpeg : "-", theme, ...some]);
fs.writeFileSync(list, JSON.stringify(all.map(({ entry, plots, title, ...s }) => s)));

if (!flags.includes("--texts")) {
  const some = all.filter(s => !names.length || names.includes(s.name) || names.includes(s.entry.id)), bare = some.filter(s => !s.shader).map(s => s.name);
  if (bare.length) await play(["--headless"], "", bare);
  console.log(`${bare.length} scenes recorded`);
  const filmed = some.filter(s => !s.title).map(s => s.name);
  if (!flags.includes("--no-films") && filmed.length) {
    const n = Math.min(4, filmed.length), raw = { dark: work + "/films", light: work + "/films/light" }, to = { dark: plates, light: plates + "/light" }; fs.mkdirSync(raw.light, { recursive: true });
    for (const theme of ["dark", "light"]) await Promise.all(Array.from({ length: n }, (_, i) => play([], raw[theme], filmed.filter((_, k) => k % n === i), theme)));
    await many(filmed.flatMap(name => [[name, "dark"], [name, "light"]]), 6, async ([name, theme]) => {
      const film = `${raw[theme]}/${name}.mp4`, still = `${to[theme]}/${name}.jpg`, s = all.find(s => s.name === name);
      // says which colours are meant, so that every browser shows the ground of the film as that of the page
      await start(ffmpeg, ["-v", "error", "-y", "-i", film, "-c", "copy", "-movflags", "+faststart", "-bsf:v", "h264_metadata=colour_primaries=1:transfer_characteristics=13:matrix_coefficients=6:video_full_range_flag=0", `${to[theme]}/${name}.mp4`]);
      const one = s.shader || ["K1", "K2", "K3", "V2", "V4", "V5", "V7"].includes(name); // here the camera moves, or a crowd: one picture says more
      await start(ffmpeg, ["-v", "error", "-y", ...(one ? ["-ss", String(s.still ?? 0.6), "-i", film, "-frames:v", "1"] : ["-i", film, "-vf", theme === "dark" ? "select='not(mod(n,5))',lagfun=decay=0.93" : "select='not(mod(n,5))',negate,lagfun=decay=0.93,negate", "-fps_mode", "vfr", "-update", "1"]), "-q:v", "3", still]);
    });
    console.log(`${filmed.length} films made, each in dark and in light`);
  }
}
for (const part of ["parity", "pages"]) { const r = spawnSync(process.execPath, [`${here}/${part}.mjs`, work + "/ticks"], { stdio: "inherit" }); if (r.status) process.exit(r.status); }
