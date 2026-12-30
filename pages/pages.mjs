// Writes all pages of site/ from pages/catalog.mjs, pages/pieces.json, the recordings and the source of the library:
//   node pages/pages.mjs [folder with recordings]      (pages/make.mjs calls it)
import fs from "fs"; import { Motion, coloured, esc, words } from "./words.mjs";
import { ENTRIES, FAMILIES } from "./catalog.mjs"; import { OLD, PAGES, name, piecePage, place, section } from "./names.mjs"; import { scenes, compare } from "./parity.mjs";
const here = new URL(".", import.meta.url).pathname, docs = here + "../site/", lib = here + "../addons/gogomotion/";
const read = f => fs.readFileSync(f, "utf8"), pieces = JSON.parse(read(here + "pieces.json")), scale = JSON.parse(read(here + "scale.json")), rec = process.argv[2] ?? here + ".work/ticks";
const plain = s => s.replace(/<[^>]+>/g, "");
const NAME = "godot-gogomotion";
const SITE = "https://godot-gogomotion.styk.tv", SOURCE = "https://github.com/styk-tv/godot-gogomotion", AUTHOR = "https://styk.tv", LINKEDIN = "https://www.linkedin.com/in/peterstyk", DISCORD = "https://discord.gg/sTbfxV9xyU", CC = "https://creativecommons.org/licenses/by/4.0/";
const INSPIRED = "https://www.linkedin.com/in/daniel-%F0%9F%94%9Cgdc-davis-36670a410/";
// The catalog has a page for each family, because sixty films and charts on one page take long to load and to scroll through.
const SCALE = "algorithms-scale.html", of = f => ENTRIES.filter(e => e.id[0] === f.id);
{ const all = [...ENTRIES.map(e => name(e.id)), ...pieces.flatMap(s => s.pieces.map(p => p.id))], twice = all.filter((n, i) => all.indexOf(n) !== i || n.includes("undefined")); if (twice.length) throw Error("names: " + twice); }
const tau = s => s?.replace(/(?<!<i>)τ/g, "<i>τ</i>");
for (const e of ENTRIES) { for (const k of ["line", "how", "where", "note"]) if (e[k]) e[k] = tau(e[k]); for (const w of e.ways ?? []) { w.n = tau(w.n); w.t = tau(w.t); } }

// ─── formulas: a small part of TeX becomes MathML ────────────────────────────────────────────────────────────────────
const GREEK = { tau: "τ", omega: "ω", nu: "ν", alpha: "α", varphi: "φ", Delta: "Δ", pi: "π" }, OPS = { cdot: "·", leftarrow: "←", le: "≤", ge: "≥", pm: "±", ldots: "…", bmod: "mod", sum: "∑", prod: "∏", lceil: "⌈", rceil: "⌉", "{": "{", "}": "}", times: "×" }, FUNCS = ["sin", "cos", "tan", "arctan", "min", "max"];
function tex(src) {
  const T = src.match(/\\[a-zA-Z]+|\\[{}]|[{}^_]|\d+(?:\.\d+)?|[a-zA-Z]+|\s+|[^\s]/g).filter(t => t.trim()); let i = 0;
  const raw = () => { let d = 1, s = src; const at = []; i++; while (d) { const t = T[i++]; if (t === "{") d++; if (t === "}") d--; if (d) at.push(t); } return at.join(" "); };
  const group = () => { if (T[i] !== "{") return atom(); i++; const o = []; while (T[i] !== "}") o.push(item()); i++; return o.length === 1 ? o[0] : `<mrow>${o.join("")}</mrow>`; };
  const atom = () => {
    const t = T[i++];
    if (t === "\\frac") { const a = group(), b = group(); return `<mfrac>${a}${b}</mfrac>`; }
    if (t === "\\sqrt") return `<msqrt>${group()}</msqrt>`;
    if (t === "\\live") { const rule = raw().replace(/ /g, ""), first = raw(); return `<mn data-live="${esc(rule)}"${rule.startsWith("100*") ? ' data-to="2"' : ""}>${first}</mn>`; } // follows the sliders
    if (t === "\\text") { const first = i === 1, s = esc(raw().replace(/ ,/g, ",").replace(/ (?=\d\b)/g, "")); return `<mtext>${first ? "" : "&#160;"}${s}${T[i] === "(" || i === T.length ? "" : "&#160;"}</mtext>`; }
    if (t === "\\ddot" || t === "\\dot") return `<mover>${group()}<mo>${t === "\\dot" ? "˙" : "¨"}</mo></mover>`;
    if (t === "{") { i--; return group(); }
    if (t[0] === "\\") { const n = t.slice(1); return GREEK[n] ? `<mi>${GREEK[n]}</mi>` : FUNCS.includes(n) ? `<mrow><mspace width=".1em"/><mi>${n}</mi>${/^[([^_]/.test(T[i] ?? "") ? "" : '<mspace width=".17em"/>'}</mrow>` : `<mo${"sum prod".includes(n) ? ' largeop="true"' : ""}>${OPS[n] ?? n}</mo>`; }
    if (/^\d/.test(t)) return `<mn>${t}</mn>`;
    if (/^[a-zA-Z]+$/.test(t)) return `<mi>${t}</mi>`;
    return `<mo${"|()[]".includes(t) ? ' stretchy="false"' : ""}${t === "|" ? ' lspace="0" rspace="0"' : ""}>${t === "-" ? "−" : esc(t)}</mo>`;
  };
  const item = () => { let a = atom(), sub, sup; while (T[i] === "_" || T[i] === "^") { const s = T[i++]; s === "_" ? sub = group() : sup = group(); } return sub && sup ? `<msubsup>${a}${sub}${sup}</msubsup>` : sub ? `<msub>${a}${sub}</msub>` : sup ? `<msup>${a}${sup}</msup>` : a; };
  const out = []; while (i < T.length) out.push(item());
  return `<math>${out.join("")}</math>`;
}

// ─── Godot's own documentation ───────────────────────────────────────────────────────────────────────────────────────
const PROPS = ["fov", "global_position", "global_basis", "seed", "time_scale", "physics_ticks_per_second", "physics_interpolation_mode"];
export function godot(name) {
  const [c, m] = name.split("."), page = c === "@GlobalScope" ? "@globalscope" : c.toLowerCase(), kind = m?.[0] === "_" ? "private-method" : PROPS.includes(m) ? "property" : "method";
  return { c, m, url: `https://docs.godotengine.org/en/stable/classes/class_${page}.html${m ? `#class-${page.replace("@", "")}-${kind}-${m.replace(/^_/, "").replace(/_/g, "-")}` : ""}` };
}
const gd = ([name, role], not) => { const g = godot(name); return `<li${not ? ' class="not"' : ""}><a href="${g.url}">${g.m ?? g.c}</a> ${g.m ? `<small>${g.c}</small>` : ""}<span>${role}</span></li>`; };

// ─── the source ───────────────────────────────────────────────────────────────────────────────────────────────────────
function source([file, find, count, before = 0, also = ""]) {
  const lines = read(lib + file).split("\n"), n = lines.findIndex(l => l.includes(find));
  if (n < 0) return null;
  let part = lines.slice(n - before, n - before + count);
  if (!also && !before) { const next = part.findIndex((l, i) => i > 0 && /^\S/.test(l) && l !== "}"); if (next > 0 && /^\S/.test(part[0])) part = part.slice(0, next); } // only this one function
  const in0 = Math.min(...part.filter(l => l.trim()).map(l => l.match(/^\t*/)[0].length));
  while (part.length && !part.at(-1).trim()) part.pop();
  return { file, n: n - before + 1, text: part.map(l => esc(l.slice(in0)).replace(/((?:^|\s)#.*|\/\/.*)$/, '<span class="c">$1</span>')).join("\n") };
}

// ─── recordings ──────────────────────────────────────────────────────────────────────────────────────────────────────
const checked = new Map();
for (const s of scenes()) if (!s.shader) { const r = compare(s, JSON.parse(read(`${rec}/${s.name}.json`))); const c = checked.get(s.entry.id) ?? { off: 0, n: 0 }; c.off = Math.max(c.off, r.off); c.n++; checked.set(s.entry.id, c); }
function recorded(e) {
  if (!e.scene || e.scene.shader) return undefined;
  const rows = JSON.parse(read(`${rec}/${e.id}.json`)).rows, out = {}, axis = { x: 0, y: 1, z: 2 };
  const get = key => { const m = /^(-?[\d.]+)([*/])(.+)$/.exec(key); if (m) { const f = get(m[3]); return f && (r => m[2] === "*" ? +m[1] * f(r) : +m[1] / f(r)); } const [a, b, c] = key.split(".");
    if (a === "pos" || a === "vel") return r => r[a][axis[b]]; if (a === "speed") return r => Math.hypot(...r.vel); if (a === "mid") return r => r.pose[3][1]; if (a === "fov") return r => r.open * 180 / Math.PI;
    const k = c ? `${a}.${b}` : key; return k in rows[0] ? r => c ? r[k][axis[c]] : r[k] : null; };
  for (const k of new Set(e.plots.flatMap(p => p.k))) { const f = get(k); if (f) out[k] = rows.map(r => Math.round(f(r) * 1e4) / 1e4); }
  return out;
}

// ─── the frame of every page ─────────────────────────────────────────────────────────────────────────────────────────
const PERSON = { "@type": "Person", name: "Peter Styk", url: AUTHOR, sameAs: [LINKEDIN, "https://github.com/styk-tv"] };
const url = file => `${SITE}/${file === "index.html" ? "" : file}`, picture = file => `og/${file.replace(".html", ".jpg")}`;
const upTo = file => file.startsWith("algorithms-") ? [["algorithms.html", "Algorithms"]] : file.startsWith("pieces-") ? [["pieces.html", "Ready-made pieces"]] : [];
// what a search engine and a shared link are told
function told(file, h1) {
  const { title, about, big } = PAGES[file], home = file === "index.html", whole = home ? title : `${title} · ${NAME}`, way = [["index.html", NAME], ...upTo(file), [file, h1]];
  const facts = home ? [{ "@type": "WebSite", "@id": SITE + "/#site", name: NAME, alternateName: "gogomotion", url: SITE + "/", description: about, inLanguage: "en", author: PERSON, license: CC },
    { "@type": "SoftwareSourceCode", name: NAME, description: about, url: SITE + "/", codeRepository: SOURCE, programmingLanguage: "GDScript", runtimePlatform: "Godot 4.8", license: "https://opensource.org/license/mit", author: PERSON, image: `${SITE}/${picture(file)}` }]
    : [{ "@type": file === "algorithms.html" || file === "pieces.html" ? "CollectionPage" : file === "licences.html" ? "WebPage" : "TechArticle", headline: title, description: about, url: url(file), image: `${SITE}/${picture(file)}`, inLanguage: "en", author: PERSON, license: CC, isPartOf: { "@type": "WebSite", "@id": SITE + "/#site", name: NAME, url: SITE + "/" } },
    { "@type": "BreadcrumbList", itemListElement: way.map(([f, n], i) => ({ "@type": "ListItem", position: i + 1, name: n, item: url(f) })) }];
  return `<title>${esc(whole)}</title>
<meta name="description" content="${esc(about)}">
<meta name="author" content="Peter Styk">
<meta name="robots" content="max-image-preview:large">
<link rel="canonical" href="${url(file)}">
<meta property="og:type" content="${home ? "website" : "article"}">
<meta property="og:site_name" content="${NAME}">
<meta property="og:title" content="${esc(title)}">
<meta property="og:description" content="${esc(about)}">
<meta property="og:url" content="${url(file)}">
<meta property="og:image" content="${SITE}/${picture(file)}">
<meta property="og:image:type" content="image/jpeg">
<meta property="og:image:width" content="1200">
<meta property="og:image:height" content="630">
<meta property="og:image:alt" content="${esc(big)}">
<meta name="twitter:card" content="summary_large_image">
<script type="application/ld+json">${JSON.stringify({ "@context": "https://schema.org", "@graph": facts }).replace(/</g, "\\u003c")}</script>`;
}
const page = ({ h1 = "", here: at, file, body, scripts = "", speed }) => `<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
${PAGES[file] ? told(file, h1) : `<title>This page does not exist · ${NAME}</title>\n<meta name="robots" content="noindex">\n<base href="/">`}
<meta name="theme-color" content="#0A0B0D">
<link rel="icon" href="favicon.svg" type="image/svg+xml">
<link rel="icon" href="favicon.ico" sizes="48x48">
<link rel="apple-touch-icon" href="apple-touch-icon.png">
<link rel="license" href="${CC}">
<link rel="stylesheet" href="site.css">
<script src="theme.js"></script>
</head>
<body>
<a class="skip" href="#main">To the content</a>
<div class="top"><div class="page"><a class="mark" href="index.html"><i>godot-</i>gogomotion</a>
<nav aria-label="Pages">${[["algorithms.html", "Algorithms"], ["pieces.html", "Ready-made pieces"], ["index.html#start", "Get started"]].map(([u, n]) => `<a href="${u}"${at === u ? " aria-current=page" : ""}>${n}</a>`).join("")}</nav>
<div class="tools">${speed ? `<div class="speed" role="group" aria-label="Speed of all films"><span>Speed</span><button data-speed="1" aria-pressed="true">1</button><button data-speed="0.25" aria-pressed="false" aria-label="A quarter">¼</button><button data-speed="0.1" aria-pressed="false" aria-label="A tenth">⅒</button></div>` : ""}<button class="theme" aria-pressed="false" aria-label="Light theme" title="Light or dark"><svg viewBox="0 0 16 16" aria-hidden="true"><circle cx="8" cy="8" r="6.6" fill="none" stroke="currentColor" stroke-width="1.6"/><path d="M8 1.4a6.6 6.6 0 0 1 0 13.2z" fill="currentColor"/></svg></button><a class="hub" href="${SOURCE}" aria-label="The source on GitHub" title="GitHub"><svg viewBox="0 0 16 16" aria-hidden="true"><path fill="currentColor" d="M8 0C3.58 0 0 3.58 0 8c0 3.54 2.29 6.53 5.47 7.59.4.07.55-.17.55-.38 0-.19-.01-.82-.01-1.49-2.01.37-2.53-.49-2.69-.94-.09-.23-.48-.94-.82-1.13-.28-.15-.68-.52-.01-.53.63-.01 1.08.58 1.23.82.72 1.21 1.87.87 2.33.66.07-.52.28-.87.51-1.07-1.78-.2-3.64-.89-3.64-3.95 0-.87.31-1.59.82-2.15-.08-.2-.36-1.02.08-2.12 0 0 .67-.21 2.2.82.64-.18 1.32-.27 2-.27.68 0 1.36.09 2 .27 1.53-1.04 2.2-.82 2.2-.82.44 1.1.16 1.92.08 2.12.51.56.82 1.27.82 2.15 0 3.07-1.87 3.75-3.65 3.95.29.25.54.73.54 1.48 0 1.07-.01 1.93-.01 2.2 0 .21.15.46.55.38A8.013 8.013 0 0 0 16 8c0-4.42-3.58-8-8-8z"/></svg></a></div></div></div>
<main id="main">
${body}
</main>
<footer><div class="page">
<div class="cols"><div><p class="name">${NAME}</p><p>Movement, impact and camera feel for Godot 4.8. What moves on these pages was filmed in Godot or is worked out in your browser. Nothing is loaded from another site.</p><p class="thanks">Motion visualisation: inspired by the motion GIFs in a series of posts by <a href="${INSPIRED}" rel="noopener">Daniel Davis</a>.</p></div>
<nav aria-label="More"><a href="algorithms.html">Sixty algorithms</a><a href="pieces.html">119 ready-made pieces</a><a href="index.html#start">Get started</a><a href="licences.html">Licences and attribution</a></nav>
<nav aria-label="Elsewhere"><a href="${SOURCE}" rel="noopener">styk-tv/godot-gogomotion</a><a href="${AUTHOR}" rel="noopener me">styk.tv</a><a href="${LINKEDIN}" rel="noopener me">Peter Styk on LinkedIn</a><a href="${DISCORD}" rel="noopener">Discord</a></nav></div>
<p>Texts, films, pictures and charts <a href="${CC}" rel="license noopener">CC BY 4.0</a>, credited to <a href="${AUTHOR}" rel="noopener">Peter Styk</a> with links to ${SITE.slice(8)} and <a href="${SOURCE}" rel="noopener">the project</a> · library and all other code <a href="licences.html#code">MIT</a> · <a href="licences.html#use">how to credit it</a></p>
<p>Something on this page is wrong or does not work? <a href="${SOURCE}/issues/new?title=${encodeURIComponent(`${file}: `)}&amp;body=${encodeURIComponent("What is wrong:\n\nWhere on the page (for example moves.jump, the chart):\n\nBrowser and device:\n")}" rel="noopener">Tell us on GitHub</a> · <a href="${SOURCE}/issues" rel="noopener">all issues</a></p>
<p>© 2026 <a href="${AUTHOR}" rel="noopener">Peter Styk</a> · <a href="${LINKEDIN}" rel="noopener">LinkedIn</a> · <a href="${SOURCE}" rel="noopener">GitHub</a> · <a href="${DISCORD}" rel="noopener">Discord</a></p>
</div></footer>
${scripts}
</body>
</html>
`;

// ─── the catalog ─────────────────────────────────────────────────────────────────────────────────────────────────────
const KIND = {
  exact: ["Exact", "calculated directly, no step error", '<circle cx="6.5" cy="6.5" r="6" fill="currentColor"/>'],
  steps: ["In small steps", "halve the step and the error halves", '<circle cx="6.5" cy="6.5" r="5.5" fill="none" stroke="currentColor"/><path d="M6.5 1a5.500 5.500 0 0 1 0 11z" fill="currentColor"/>'],
  godot: ["Godot’s engine", "the engine does it", '<circle cx="6.5" cy="6.500" r="5.500" fill="none" stroke="currentColor"/>'],
  gpu: ["Graphics card", "a shader does it", '<path d="M0 0h5.500v5.500H0zM7.500 0H13v5.500H7.500zM0 7.500h5.500V13H0zM7.500 7.500H13V13H7.500z" fill="currentColor"/>'],
};
const usedBy = id => pieces.flatMap(s => s.pieces.filter(p => p.uses.includes(id)).map(p => ({ ...p, s: s.id })));

function entry(e) {
  const [kind, , icon] = KIND[e.kind], src = source(e.code) ?? (e.fallback && source(e.fallback)), used = usedBy(e.id), meets = [["At a wall", e.wall], ["Gravity", e.gravity], ["In a freeze", e.freeze]].filter(m => m[1] && m[1] !== "–"), c = checked.get(e.id);
  if (!src) throw Error("no source for " + e.id + " " + e.code);
  const steps = e.steps && (Math.max(...e.steps) <= 0.00001 ? `<p class="small">Played with steps of 1/30, 1/60, 1/120 and 1/240 s: never more than 0.00001 u from the exact path.</p>`
    : `<div class="steps" role="img" aria-label="Largest error for four lengths of a step">${e.steps.map((x, i) => `<span${i === 2 ? ' class="now"' : ""}>1/${[30, 60, 120, 240][i]} s</span><i${i === 2 ? ' class="now"' : ""} style="width:${Math.max(1, x / Math.max(...e.steps) * 100).toFixed(1)}%"></i><span${i === 2 ? ' class="now"' : ""}>${x} ${e.unit ?? "u"}</span>`).join("")}</div><p class="small">Gogomotion takes steps of 1/120 s.</p>`);
  const plate = e.panel ? "" : `<div class="plate${e.scene.crowd || e.scene.style ? " full" : ""}"><div class="film"><video data-src="plates/${e.id}.mp4" data-poster="plates/${e.id}.jpg" muted loop playsinline preload="none" aria-label="Film: ${esc(e.title)}"></video></div><canvas aria-hidden="true"></canvas><span class="hud"></span></div>
<div class="play"><button class="run" aria-label="Pause"></button><input type="range" min="0" max="1000" value="0" aria-label="Time">${e.scene.shader ? "" : `<div class="switch" role="group" aria-label="Which picture"><button data-mode="film">Godot’s film</button><button data-mode="live">Live here</button></div>`}</div>`;
  const side = [];
  side.push(`<div class="said">${e.say ? "<h3>The sentence</h3>" : ""}<span class="syntax">${esc(e.name)}</span></div>`);
  if (e.say) side.push(`<div class="editor"><pre aria-hidden="${e.scene.shader ? "false" : "true"}">${coloured(e.say)}</pre>${e.scene.shader ? "" : `<textarea spellcheck="false" autocapitalize="off" autocomplete="off" aria-label="The sentence, can be changed">${esc(e.say)}</textarea>`}</div>${e.scene.shader ? "" : `<p class="fault" role="status"></p><div class="sliders"></div>`}`);
  if (e.ways?.length) side.push(`<div class="whatif"><h3>What if …</h3><div class="row"><button data-way="-1" aria-pressed="true">As filmed</button>${e.ways.map((w, i) => `<button data-way="${i}" aria-pressed="false">${w.n}</button>`).join("")}</div><p data-rest="Choose one, move a slider, or write something else.">Choose one, move a slider, or write something else.</p></div>`);
  side.push(`<div class="law"><h3>The law</h3>${e.law.map(tex).join("")}<p>${e.where}</p></div>`);
  const extra = e.panel === "tick" ? `<div class="row" style="display:flex;gap:6px;margin-bottom:12px"><button data-hz="60" aria-pressed="true">60 ticks a second</button><button data-hz="30" aria-pressed="false">30 ticks a second</button></div><div data-panel="tick"></div>` : e.panel ? `<div data-panel="${e.panel}"></div>` : "";
  return `<article class="entry" id="${name(e.id)}" data-id="${e.id}"${e.panel ? "" : " data-plate"}>
<div class="bench"><div class="main"><h2><a href="#${name(e.id)}"><span class="no">${e.id}</span>${e.title}</a></h2>
<p class="line">${e.line}</p>
<p class="kind"><svg viewBox="0 0 13 13" aria-hidden="true">${icon}</svg><span><b>${kind}</b> · ${e.err}</span><a class="addr" href="#${name(e.id)}">${name(e.id)}</a></p>
${plate}${extra}<div class="charts"></div></div><div class="side">${side.join("\n")}</div></div>
<div class="facts3"><div class="how"><h3>How it works</h3>${e.how}${e.note ? `<p>${e.note}</p>` : ""}</div>
<div><h3>${e.uses.length ? "Godot does this part" : "Godot’s part"}</h3><ul class="gd">${e.uses.map(u => gd(u)).join("") || "<li>None: plain arithmetic in GDScript.</li>"}</ul>${e.same ? `<h3 style="margin-top:14px">The same numbers from Godot</h3><ul class="gd">${e.same.map(u => gd(u)).join("")}</ul>` : ""}${e.notused ? `<h3 style="margin-top:14px">Left out on purpose</h3><ul class="gd">${e.notused.map(u => gd(u, true)).join("")}</ul>` : ""}</div>
<div>${meets.length ? `<h3>When it meets something</h3><dl class="meets">${meets.map(([a, b]) => `<dt>${a}</dt><dd>${b}</dd>`).join("")}</dl>` : ""}${steps ? `<h3>Does the frame rate matter?</h3>${steps}` : ""}${e.cost ? `<h3>What it costs</h3><p class="small">${e.cost} µs for one value, on an Apple M2 Max.</p>` : ""}${c ? `<h3>Is the browser’s version true?</h3><p class="small">${c.n > 1 ? `This scene and its ${c.n - 1} “what if${c.n > 2 ? "s" : ""}”` : "This scene"} differ from the recording in Godot by at most ${c.off < 0.0001 ? "0.0001" : (Math.ceil(c.off * 1e4) / 1e4)}, in every tick.</p>` : ""}</div></div>
${e.table ? `<div class="scroll"><table><tr><th>What</th><th>Moves</th><th>Who does it</th></tr>${e.table.map(r => `<tr>${r.map(x => `<td>${x}</td>`).join("")}</tr>`).join("")}</table></div>` : ""}
<div class="more">${e.scene && !e.scene.shader ? `<details class="numbers"><summary>The numbers behind the chart</summary></details>` : ""}<details><summary>The code: ${src.file}, line ${src.n}</summary><pre>${src.text}</pre></details>${used.length ? `<details><summary>${used.length === 1 ? "One ready-made piece uses" : `${used.length} ready-made pieces use`} it</summary><ul class="prints old" style="margin-top:12px">${used.slice(0, 12).map(print).join("")}</ul>${used.length > 12 ? `<p class="small" style="margin-top:12px">And ${used.length - 12} more: ${used.slice(12).map(p => `<a href="${piecePage(p.s)}#${p.id}">${esc(p.name)}</a>`).join(", ")}.</p>` : ""}</details>` : ""}</div>
</article>`;
}
const print = p => `<li><a href="${piecePage(p.id.split(".")[0])}#${p.id}"><span class="shot"><img src="thumbs/${p.id.replace(".", "/")}.jpg" alt="" width="480" height="300" loading="lazy"></span>${esc(p.name)}</a></li>`;

const head = (title, line) => `<header class="intro"><h1>${title}</h1><p class="lead">${line}</p></header>`;
// ten curves beside each other
const TEN = [["C1", "in(2, 400ms)", "in", 2, 0.4], ["C2", "out(2, 400ms)", "out", 2, 0.4], ["C3", "both(3, 400ms)", "both", 3, 0.4], ["C4", "follow(80ms)", "follow", 0.08, 0], ["C5", "spring(4hz, 0.3)", "spring", 4, 0.3], ["C6", "decay(80ms)", "decay", 0.08, 0], ["C7", "kick(4hz, 0.25)", "kick", 4, 0.25], ["C8", "shake(9hz, 150ms)", "shake", 9, 0.15], ["C9", "hold(200ms)", "hold", 0.2, 0], ["C10", "fall(74u/s2)", "fall", 0, 0]];
const ten = `<div class="ten">${TEN.map(([id, say, kind, a, b]) => {
  const f = t => kind === "fall" ? 1 - ((t - 0.2) / 0.2) ** 2 : Motion.share(kind, t, a, b, 17), X = t => t / 0.5 * 200, Y = y => 78 - y * 52;
  let d = `M0 ${Y(returnsTo(kind) ? 0 : 0)}`; const start = 0.05; let was = 0;
  for (let i = 0; i <= 180; i++) { const t = i / 180 * 0.45, y = kind === "fall" && t > 0.4 ? 0 : f(t); if (kind === "hold" && y !== was) d += `H${X(t + start).toFixed(1)}`; d += `L${X(t + start).toFixed(1)} ${Y(y).toFixed(1)}`; was = y; if (!i) d = `M0 ${Y(0)}H${X(start)}` + (y ? `V${Y(y).toFixed(1)}` : ""); }
  return `<a href="${place(id)}"><svg viewBox="0 0 200 122" aria-hidden="true"><path d="M0 ${Y(0)}H200M0 ${Y(1)}H200" stroke="var(--edge)"/><path class="c" d="${d}" fill="none" stroke="var(--trace)" stroke-width="2" stroke-linejoin="round"/></svg>${say}</a>`;
}).join("")}</div>`;
function returnsTo() { return 0; }
const COST = [["Godot ease()", 0.02, 0.02, 1], ["Godot Tween.interpolate_value", 0.05, 0.07, 1], ["in, out, both", 0.26, 0.45], ["follow", 0.48, 0.48], ["decay", 0.62, 0.62], ["spring", 0.66, 0.73], ["hold", 0.82, 0.82], ["kick", 0.85, 0.93], ["shake", 1.3, 1.3]];
const cost = `<div class="panel"><h2>What one value costs</h2><p>Godot’s own functions are quicker: most of the difference is the price of calling any GDScript function at all. A hero with all its sentences needs about 19 values in a tick, some 10 µs of the 16&#8239;667 that a tick lasts. So the curves are not where the time goes. The search for the floor is (<a href="#H4">H4</a>).</p><div class="bars">${COST.map(([n, a, b, g]) => `<code>${n}</code><i${g ? ' class="godot"' : ""} style="width:${b / 1.3 * 100}%"></i><span>${a === b ? a : a + " – " + b} µs</span>`).join("")}</div></div>`;
const matrix = `<div class="panel"><h2>What becomes of a move</h2><div class="scroll"><table><tr><th>Move</th><th>At a wall</th><th>Gravity</th><th>In a freeze</th></tr>${ENTRIES.filter(e => e.id[0] === "M").map(e => `<tr><td><a href="#${name(e.id)}">${e.id}</a> <code>${esc(e.name)}</code></td><td>${e.wall}</td><td>${e.gravity}</td><td>${e.freeze}</td></tr>`).join("")}</table></div></div>`;
const contact = `<div class="panel"><h2>One contact, step by step</h2>
<ol class="flow"><li><b>Sweep</b>Godot moves the shape along the way of this step, up to the first contact.</li><li><b>Which kind?</b>Steeper than 45° is a wall, flatter a floor or a ceiling. A corner that catches by less than 0.3 u is let by.</li><li><b>Tell the sentences</b><code>touch(wall)</code> is sent, with how late it is heard. They may start a new move, freeze, squash, throw sparks.</li><li><b>Still pushing?</b>If the body still runs into the wall, that part of its speed is taken away.</li><li><b>Slide</b>The rest of the way is turned along the wall and swept again, up to four times.</li></ol></div>
<div class="panel"><h2>What a body notices, and what a sentence can make of it</h2><div class="scroll"><table><tr><th>It happens</th><th>When</th><th>For example</th></tr>
${[["on touch(wall)", "It runs into something steep. A name of your own instead of <code>wall</code>: <code>set_meta(\"gogomotion\", \"crate\")</code> on the collider", "x.kick: on touch(wall) actor go 1.65u along up fall(68u/s2) keep 1, actor.vel * -1 along normal"], ["on leave(wall)", "The wall has ended, or the body has let go", "x.drop: on leave(wall) actor go along vel fall(200u/s2) keep 1"], ["on land", "The feet reach the floor, at the exact moment", "x.land: on land actor.stretch * 1.35 decay(60ms), emit dust 5 out(2, 300ms) at feet"], ["on leave", "The floor is gone: an edge, or a jump", "x.off: on leave actor.lean + 12deg follow(90ms)"], ["while air", "For as long as nothing is below the feet", "x.air: while air actor.stretch * 0.9 follow(60ms)"], ["while wall", "In the air and against a wall", "x.run: while wall actor go over wall keep 1, emit spark every 40ms at feet"], ["while ramp", "On a collider called <code>ramp</code>; <code>rail</code> works the same way", "x.tilt: while ramp actor.lean = normal follow(40ms)"], ["… if rising", "Only on the way up; also <code>falling</code>, <code>ground</code>, <code>air</code>", "x.short: on release(jump) actor.vel * 0.5 along up if rising"]].map(([a, b, c]) => `<tr><td><code>${a}</code></td><td>${b}</td><td><code>${coloured(c).replace(/^<span class="w-id">x<\/span>.*?<span class="w-sign">:<\/span> |^.*?:<\/span>\s*/, "")}</code></td></tr>`).join("")}</table></div></div>
<div class="panel"><h2>Who decides about gravity?</h2><div class="scroll"><table><tr><th>The body</th><th>falls with</th><th>See</th></tr>
<tr><td>jumps, leaps, slams</td><td>the number in its own <code>fall(…)</code></td><td><a href="#M4">M4</a>, <a href="#M5">M5</a></td></tr><tr><td>swings on a rope</td><td>the number in its own <code>fall(…)</code></td><td><a href="#M6">M6</a></td></tr><tr><td>walks off an edge</td><td><code>motion.gravity</code>, 74 u/s² unless you change it</td><td><a href="#H4">H4</a></td></tr><tr><td>dashes, circles, runs along a wall</td><td>nothing, for as long as it lasts</td><td><a href="#M1">M1</a>, <a href="#M7">M7</a></td></tr><tr><td>has ended such a move in the air</td><td>the gravity it had before, or else <code>motion.gravity</code></td><td><a href="#M1">M1</a></td></tr><tr><td>any of them</td><td>times <code>actor.gravity</code>, a value that every curve can move</td><td><a href="#C10">C10</a></td></tr></table></div></div>`;
const med = (k, n) => scale[k].find(r => r[0] === n)[1];
const scaleData = { t: "Time for all bodies", u: "milliseconds of the processor, for each tick", xt: "number of bodies", log: 1, high: 330, right: 150, wide: 980, x0: 1, x1: 100000, y0: 0.01, y1: 100, lines: [{ y: 16.67, t: "a whole tick at 60 a second", short: "a whole tick" }], series: [{ n: "with collisions", pts: scale.node }, { n: "bare GogomotionPlayer", pts: scale.player }, { n: "a crowd, on a hit", pts: scale.crowd_event }] };
const atScale = `<section class="family">${head("At scale", "One hero or a hundred thousand pieces of rubble: the same sentences, three ways to run them.")}
<div class="words"><p>A <b>Gogomotion node</b> moves a real body, with collisions and floors: about ${med("node", 1).toFixed(2)} ms a tick for a hero that runs, jumps and lands. A bare <b>GogomotionPlayer</b> does the sums and leaves the world to you: ${med("player", 1).toFixed(2)} ms. A <b>crowd</b> costs the processor only when something happens to it: ${(med("crowd_event", 10000) / 10000 * 1000).toFixed(2)} µs for each body that is hit, and between two hits 0.0002 ms for all of them together, whether they are a hundred or a hundred thousand.</p></div>
<div data-still='${esc(JSON.stringify(scaleData)).replace(/'/g, "&#39;")}' style="margin-top:26px"></div>
<div class="scroll"><table><tr><th>Bodies</th>${[1, 10, 100, 1000, 10000, 100000].map(n => `<th>${n.toLocaleString("en").replace(/,/g, " ")}</th>`).join("")}</tr>${[["Gogomotion node, with collisions", "node"], ["Bare GogomotionPlayer", "player"], ["Crowd, all hit at once", "crowd_event"], ["Crowd, nothing new", "crowd_tick"]].map(([n, k]) => `<tr><td>${n}</td>${[1, 10, 100, 1000, 10000, 100000].map(c => { const r = scale[k].find(r => r[0] === c); return `<td>${r ? (r[1] < 0.01 ? "0.0002" : r[1].toFixed(r[1] < 1 ? 2 : 1)) + " ms" : "–"}</td>`; }).join("")}</tr>`).join("")}</table></div>
<p class="small" style="margin-top:14px">Middle of three runs with Godot 4.8 on an Apple M2 Max, editor build, by pages/scale.gd. What the graphics card needs is not included: it was not measured.</p></section>`;

const EXTRA = { C: ten + cost, M: matrix, H: contact };
const shot = e => `<li><a href="${place(e.id)}" data-id="${e.id}"><span class="shot both">${e.panel ? `<svg viewBox="0 0 200 100" aria-hidden="true">${e.panel === "tick" ? '<path fill="var(--edge)" d="M12 26h56v14H12zM71 26h56v14H71zM130 26h56v14h-56z"/><path fill="var(--line)" d="M12 46h27v9H12zM41.500 46h27v9h-27zM71 46h27v9H71zM100.500 46h27v9h-27zM130 46h27v9h-27zM159.500 46h27v9h-27z"/><path stroke="var(--when)" stroke-width="1.500" d="M88 18v58"/><path stroke="var(--trace)" stroke-width="4" d="M88 72h10"/>' : '<path stroke="var(--trace)" stroke-width="2" fill="none" d="M14 78h28V60h28V43h28V26h28V12h28"/><path stroke="var(--what)" stroke-width="2" d="M42 78L182 8"/>'}</svg>` : `${["", "light/"].map(of => `<img class="${of ? "light" : "dark"}" src="plates/${of}${e.id}.jpg" alt="" width="560" height="280" loading="lazy">`).join("")}<video data-src="plates/${e.id}.mp4" muted loop playsinline preload="none" aria-hidden="true"></video>`}</span><em>${e.id}</em>${esc(plain(e.title))}</a></li>`;
const rail = at => `<nav class="rail" aria-label="Algorithms"><a href="algorithms.html"${at ? "" : ' class="here" aria-current="page"'}>All sixty</a>${FAMILIES.map(f => `<a href="${section(f.id)}"${f === at ? ' class="here" aria-current="page"' : ""}>${f.title}</a>${f === at ? `<ol>${of(f).map(e => `<li><a href="#${name(e.id)}"><span>${e.id}</span>${esc(plain(e.title))}</a></li>`).join("")}</ol>` : ""}`).join("")}<a href="${SCALE}"${at === "scale" ? ' class="here" aria-current="page"' : ""}>At scale</a></nav>`;
const ORDER = [...FAMILIES.map(f => [section(f.id), f.title]), [SCALE, "At scale"]];
const onward = i => `<nav class="onward" aria-label="Next section">${[[ORDER[i - 1] ?? ["algorithms.html", "All sixty"], "Before"], [ORDER[i + 1] ?? ["algorithms.html", "All sixty"], "Next"]].map(([[u, n], w]) => `<a href="${u}"><span>${w}</span>${n}</a>`).join("")}</nav>`;
const near = (html, own) => html.replace(/href=["']#([A-Z]\d+)["']/g, (all, id) => `href="${section(id) === own ? "" : section(id)}#${name(id)}"`); // the texts name algorithms of every section
// #M4 was the address of an algorithm before they had names
const OLDWAY = `<script>{ const go = () => { const id = location.hash.slice(1), at = /^([A-Z]\\d+|f[A-Z]|scale)$/.test(id) && document.querySelector('[data-id="' + id + '"]'); if (at) location.replace(at.href || "#" + at.id); }; go(); addEventListener("hashchange", go); }</script>`;
const scripts = (data, js) => `<script src="motion.js"></script>\n<script${js ? ` src="${js}">` : `>${data}`}</script>\n<script src="plate.js"></script>\n${OLDWAY}`;
// numbers of a sentence that change nothing in this scene: the plate shows no slider for them
const plateSource = read(docs + "plate.js"), part = (a, b) => plateSource.slice(plateSource.indexOf(a), plateSource.indexOf(b));
const numbers = new Function(part("const ARG = {", "function colour(") + part("function numbers(", "// ─── what else changes") + "return numbers")();
function idle(e) {
  if (!e.scene || e.scene.shader) return undefined;
  const out = {}, play = (spec, say) => { const book = new Motion.Book(words); if (!book.load(say)) return ""; const r = Motion.run({ ...spec, say }, book, ["actor.stretch", "actor.lean", "actor.spin", "world.time"]); return JSON.stringify([r.samples.map(({ signals, ...q }) => q), r.thrown, r.events]); };
  for (const way of [{}, ...(e.ways ?? [])]) {
    const spec = Motion.stage(e, way), book = new Motion.Book(words); book.load(spec.say); const as = play(spec, spec.say);
    const none = numbers(book.marks).flatMap((n, i) => { const m = book.marks[n.i]; return [0.1, 0.5, 0.9].every(f => play(spec, spec.say.slice(0, m.from) + +(n.min + (n.max - n.min) * f).toFixed(2) + m.unit + spec.say.slice(m.to)) === as) ? [i] : []; });
    if (none.length) out[way.n ?? ""] = none;
  }
  return Object.keys(out).length ? out : undefined;
}
const slim = e => ({ idle: idle(e), say: e.say, scene: e.scene, plots: e.plots, ways: e.ways, data: e.data, rec: recorded(e) });
for (const old of fs.readdirSync(docs)) if (/^(catalog.*\.js|(algorithms|pieces)-.*\.html)$/.test(old)) fs.rmSync(docs + old);
FAMILIES.forEach((f, i) => {
  const file = section(f.id), js = file.replace("algorithms", "catalog").replace(".html", ".js");
  fs.writeFileSync(docs + js, `// Written by pages/pages.mjs from pages/catalog.mjs.\nconst CATALOG = ${JSON.stringify({ words, entries: Object.fromEntries(of(f).map(e => [e.id, slim(e)])) })};\n`);
  fs.writeFileSync(docs + file, page({ file, h1: f.title, here: "algorithms.html", speed: 1, scripts: scripts("", js),
    body: near(`<div class="page catalog">${rail(f)}\n<div><section class="family">${head(f.title, f.line)}<div class="words">${f.text}<p class="small"><a href="algorithms.html#read">How to read a plate</a></p></div>${of(f).length > 1 ? `<ol class="jump">${of(f).map(e => `<li><a href="#${name(e.id)}"><span>${e.id}</span>${esc(plain(e.title))}</a></li>`).join("")}</ol>` : ""}${EXTRA[f.id] ?? ""}\n${of(f).map(entry).join("\n")}</section>\n${onward(i)}</div></div>`, file) }));
});
fs.writeFileSync(docs + SCALE, page({ file: SCALE, h1: "At scale", here: "algorithms.html", scripts: scripts('const CATALOG = { words: "", entries: {} };'), body: `<div class="page catalog">${rail("scale")}\n<div>${atScale}\n${onward(FAMILIES.length)}</div></div>` }));
const overview = `<div class="page catalog">${rail()}
<div><header class="intro"><h1>Sixty algorithms</h1><p class="lead">Everything that moves in ${NAME} is worked out from time, by one of these. Here they are with films from Godot, charts of the same moment, the law behind each, and sentences that you can change right here.</p>
<ul class="facts"><li><b>0 keyframes</b>No AnimationPlayer, no Tween, no drawn curve. Every value is calculated for its moment.</li><li><b>${[...checked.values()].reduce((n, c) => n + c.n, 0)} scenes</b>played in Godot and in this page, and compared tick by tick.</li><li><b>≤ ${(Math.ceil(Math.max(...[...checked.values()].map(c => c.off)) * 1e4) / 1e4)}</b>is the largest difference between the two, in cube edges.</li></ul>
</header>
<div class="overview">${FAMILIES.map(f => `<div class="sheet"><h2><a href="${section(f.id)}" data-id="f${f.id}">${f.title}</a></h2><p>${f.line}</p><ul class="prints">${of(f).map(shot).join("")}</ul></div>`).join("\n")}
<div class="sheet"><h2><a href="${SCALE}" data-id="scale">At scale</a></h2><p>One hero or a hundred thousand pieces of rubble: what it costs, in a chart and a table.</p></div></div>
<div class="panel" id="read"><h3>How to read a plate</h3><p>One cube edge is 1 u. The outlines are exposures, twelve a second: where they stand close together, the body is slow. <span class="w-what">Blue</span> is its speed, grey its gravity, <span class="w-only">green</span> the normal of a wall and the states <em>air</em>, <em>wall</em> and <em>freeze</em>, <span class="w-when">pink</span> what happens. The dots in a chart were recorded in Godot. Point at a chart to hold the film at that moment.</p>
<p>Four kinds: ${Object.values(KIND).map(([n, t, i]) => `<span class="kind" style="display:inline-flex;margin:0 18px 0 0"><svg viewBox="0 0 13 13" aria-hidden="true">${i}</svg><span><b>${n}</b>, ${t}</span></span>`).join("")}</p></div></div></div>`;
fs.writeFileSync(docs + "algorithms.html", page({ file: "algorithms.html", h1: "Sixty algorithms", here: "algorithms.html", body: overview, scripts: `<script src="films.js"></script>\n${OLDWAY}` }));

// ─── the first page ──────────────────────────────────────────────────────────────────────────────────────────────────
const HELLO = "hello.jump: on jump actor go 1.5u along up fall(34u/s2), actor.stretch * 0.8 decay(80ms); on land actor.stretch * 1.4 kick(4hz, 0.3), actor.lean + 9deg kick(3hz, 0.25)";
const START = `extends Node3D

var motion := Gogomotion.new()

func _ready() -> void:
	motion.body = $Hero              # a CharacterBody3D
	motion.looks = $Hero/Mesh        # only this is squashed and leaned
	motion.camera = $Camera3D
	motion.setup = ["hero.gogomotion"]
	add_child(motion)

func _physics_process(_delta: float) -> void:
	motion.player.signals.stick = Input.get_action_strength("ui_right")
	if Input.is_action_just_pressed("ui_accept"):
		motion.send("jump", "", 0.12)`;
const HERO = "hero.run: with stick actor.vel = 0u/s..13u/s follow(60ms) along aim if ground\nhero.jump: on jump actor go 2.6u along up fall(74u/s2) if ground keep 1, emit dust 5 out(2, 300ms) at feet\nhero.crash: on touch(wall) actor.stretch * 0.8 decay(50ms)\nhero.camera: always cam.pos = actor follow(120ms)";
const first = `<section class="hero"><canvas class="field" role="img" aria-label="Yes, let’s go."></canvas><h1><span>gogomotion</span></h1><canvas class="letters" aria-hidden="true"></canvas>
<div class="page"><div><p class="pitch">Movement, impact and camera feel for Godot 4. <span>Written as sentences, calculated from time. Not a single keyframe.</span></p><p class="go"><a href="algorithms.html">See the sixty algorithms</a><a href="#start">Get started</a></p></div>
<div><p class="hint">This sentence moves the letters. Touch one, then change a number.</p><div class="editor"><pre aria-hidden="true">${coloured(HELLO)}</pre><textarea spellcheck="false" autocapitalize="off" autocomplete="off" aria-label="The sentence that moves the letters">${esc(HELLO)}</textarea></div><p class="fault" role="status"></p></div></div></section>
<section class="band"><div class="page"><h2>One line says it all</h2><p class="lead">No timeline, no curve editor, no state machine. A sentence says when, what, how much, along which curve and on which condition. Save the file, and the running game moves differently.</p>
<ul class="taken"><li class="w-when"><code>on jump</code><b>When</b><p>An event, a state, a signal, or always.</p></li><li class="w-what"><code>actor go … along up</code><b>What</b><p>The body, the target, the camera, time itself.</p></li><li style="color:var(--ink)"><code>2.6u</code><b>How much</b><p>In cube edges, degrees, or as a factor.</p></li><li class="w-curve"><code>fall(74u/s2)</code><b>Along which curve</b><p>One of ten, each a formula of elapsed time.</p></li><li class="w-only"><code>if ground keep 1</code><b>Only if, and how</b><p>Conditions, delays, what is kept.</p></li></ul></div></section>
<section class="band" id="sheet"><div class="page"><h2>Sixty algorithms</h2><p class="lead">These pictures are exposures at equal times, taken from films of the real library: where the bodies stand close, they are slow. Each leads to its chart, its law, the parts of Godot behind it and a sentence to play with.</p>
${FAMILIES.map(f => `<div class="sheet"><h3><a href="${section(f.id)}">${f.title}</a></h3><p>${f.line}</p><ul class="prints">${of(f).map(shot).join("")}</ul></div>`).join("\n")}</div></section>
<section class="wave"><video data-src="plates/G3.mp4" data-poster="plates/G3.jpg" muted loop playsinline preload="none" aria-label="A wave runs through 2760 blocks"></video><div class="page"><h2 style="font:650 clamp(30px,4vw,58px)/1.06 var(--wide);letter-spacing:-.045em;color:var(--ink);margin:0 0 12px">One hit, ${(60 * 46).toLocaleString("en").replace(",", " ")} answers</h2><p class="lead" style="margin:0 0 10px">The same sentences run on the graphics card. A <a href="${place("G3")}">wave</a> costs the processor ${(med("crowd_event", 10000) / 10000 * 1000).toFixed(2)} µs for each body it reaches, and nothing at all afterwards. <a href="${SCALE}">What a hundred thousand cost</a></p></div></section>
<section class="band" id="start"><div class="page"><h2>Get started</h2><p class="lead">Copy <code>addons/gogomotion</code> into your project. There is no plugin to switch on. Write a file with sentences, and give a Gogomotion node your body.</p>
<div class="bench" style="grid-template-columns:repeat(auto-fit,minmax(min(100%,420px),1fr))"><div class="side"><h3>hero.gogomotion</h3><div class="editor"><pre>${coloured(HERO)}</pre></div><p class="small" style="margin-top:12px">Switch on Project Settings → Physics → Common → Physics Interpolation. The collision shape should begin 0.3 u above the feet: floors and steps are felt with rays.</p></div><div class="side"><h3>hero.gd</h3><div class="editor"><pre style="overflow-wrap:normal;white-space:pre;overflow-x:auto">${esc(START).replace(/(#.*)$/gm, '<span class="w-note">$1</span>')}</pre></div></div></div></div></section>
<section class="band" id="pieces"><div class="page"><h2>119 ready-made pieces</h2><p class="lead">You need not start from nothing. <code>use jump.body, camera.look_ahead</code> takes these into your own file.</p>
${pieces.map(s => `<div class="sheet"><h3><a href="${piecePage(s.id)}">${esc(s.name)}</a></h3><p>${esc(s.line)}</p><ul class="prints old">${s.pieces.map(p => print({ ...p, s: s.id })).join("")}</ul></div>`).join("\n")}</div></section>`;
fs.writeFileSync(docs + "index.html", page({ file: "index.html", here: "index.html", body: first, scripts: `<script src="motion.js"></script>\n<script>const WORDS = ${JSON.stringify(words)};</script>\n<script src="field.js"></script>\n<script src="hello.js"></script>\n<script src="films.js"></script>` }));

// ─── what may be done with it ────────────────────────────────────────────────────────────────────────────────────────
const link = (u, n) => `<a href="${u}">${n}</a>`, credit = `From ${link(SITE, NAME)} by ${link(AUTHOR, "Peter Styk")}, ${link(CC, "CC BY 4.0")}. Project: ${link(SOURCE, "styk-tv/" + NAME)}.`;
fs.writeFileSync(docs + "licences.html", page({ file: "licences.html", h1: "Licences and attribution", here: "licences.html", body: `<div class="page terms"><header class="intro"><h1>Licences and attribution</h1><p class="lead">The library is yours to build games with, under the MIT License. What this site says and shows is yours to use under CC BY 4.0, with credit to Peter Styk and links to the site and the project.</p></header>
<section id="use"><h2>Use and attribution</h2><p>You may copy, share and change what you find here, for any purpose, also a commercial one, as long as you give credit: name the author, link this site or the page you used, link the project and the licence, and say whether you changed anything.</p>
<div class="scroll"><table><tr><th>What</th><th>Licence</th><th>Credit</th></tr>
<tr><td><b>The content of this site</b>: its texts, films, pictures, charts and measured numbers</td><td>${link(CC, "CC BY 4.0")}<br>${link("CC-BY-4.0.txt", "full text")}</td><td>Peter Styk, ${link(AUTHOR, "styk.tv")}<br>${link(SITE, SITE.slice(8))}<br>${link(SOURCE, "styk-tv/" + NAME)}</td></tr>
<tr><td><b>The code</b>: the library in <code>addons/gogomotion</code>, the sentences, the examples, the tests, and the scripts of this site</td><td>${link("#code", "MIT")}</td><td>Keep the copyright notice with every copy of the code, in a game for example among its licences.</td></tr>
<tr><td><b>The fonts</b>: Unbounded, Archivo and JetBrains Mono</td><td>SIL Open Font License 1.1</td><td>${["unbounded", "archivo", "jetbrains-mono"].map((f, i) => link(`fonts/${f}-OFL.txt`, ["Unbounded", "Archivo", "JetBrains Mono"][i])).join("<br>")}</td></tr>
<tr><td><b>Motion visualisation</b>: the motion GIFs in the LinkedIn posts of Daniel Davis were the inspiration for the library and this site</td><td>The posts are his own</td><td><a href="${INSPIRED}" rel="noopener">Daniel Davis</a><br>on LinkedIn</td></tr></table></div></section>
<section id="credit"><h2>Credit, ready to copy</h2><p>As text:</p><pre>From ${NAME} (${SITE}), by Peter Styk (${AUTHOR}), licensed CC BY 4.0 (${CC}). Project: ${SOURCE}</pre>
<p>As HTML. Put the address of the page you used in the first link, and write “Adapted from” if you changed something:</p><pre>${esc(credit)}</pre><p>It looks like this: ${credit}</p></section>
<section id="code"><h2>The code</h2><p>The same text lies in the project and in <code>addons/gogomotion</code>, so it comes along when you copy the folder.</p><pre>${esc(read(here + "../LICENSE").trim())}</pre></section>
<section id="thanks"><h2>Thanks</h2><p>Motion visualisation credit goes to <a href="${INSPIRED}" rel="noopener">Daniel Davis</a>. The motion GIFs in his series of LinkedIn posts were the inspiration for the library and for this site.</p><p>The author: ${link(AUTHOR, "Peter Styk")} · ${link(LINKEDIN, "LinkedIn")} · ${link(SOURCE, "GitHub")} · ${link(DISCORD, "Discord")}</p></section></div>` }));

// ─── the ready-made pieces ───────────────────────────────────────────────────────────────────────────────────────────
const together = text => text.split("\n\n").map(b => { const [id, ...rest] = b.split("\n"), whole = `${id}: ${rest.join("\n")}`; return coloured(whole).replace(/^(<span class="w-id">.*?)<span class="w-sign">:<\/span> /, "$1\n"); }).join("\n\n");
for (const s of pieces) fs.writeFileSync(docs + piecePage(s.id), page({ file: piecePage(s.id), h1: s.name, here: "pieces.html", speed: 1, scripts: '<script src="pieces.js"></script>',
  body: `<div class="page"><header class="intro" style="padding-bottom:0"><h1>${esc(s.name)}</h1><p class="lead" style="margin:0">${esc(s.line)}</p></header>
<ul class="sections" aria-label="Sections">${pieces.map(o => `<li><a href="${piecePage(o.id)}"${o === s ? " aria-current=page" : ""}>${esc(o.name)}</a></li>`).join("")}</ul>
<div class="cards">
${s.pieces.map(p => `<article class="card" id="${p.id}">
<video data-src="films/${p.id.replace(".", "/")}.mp4" poster="thumbs/${p.id.replace(".", "/")}.jpg" muted loop playsinline preload="none"></video>
<div class="play"><input type="range" min="0" max="1000" value="0" aria-label="Time in ${esc(p.name)}"></div>
<h2>${esc(p.name)}</h2>
<p>${tau(esc(p.line))}</p>
<pre>${coloured(p.say)}</pre>
<p class="algos">Algorithms${p.uses.map(u => ENTRIES.some(e => e.id === u) ? ` <a href="${place(u)}" title="${esc(plain(ENTRIES.find(e => e.id === u).title))}">${name(u)}</a>` : ` <span title="takes in other pieces">${u}</span>`).join("")}</p>
${p.more ? `<details><summary>Plays together with</summary><pre>${together(p.more)}</pre></details>` : ""}
</article>`).join("\n")}
</div></div>` }));
const USE = "hero.library: use jump.body, trace.afterimages, camera.look_ahead";
fs.writeFileSync(docs + "pieces.html", page({ file: "pieces.html", h1: "Ready-made pieces", here: "pieces.html", body: `<div class="page"><header class="intro"><h1>119 ready-made pieces</h1><p class="lead">Each is a sentence that has been tuned and filmed: a hit, a dash, a jump, a camera. Take it into your own file by its name, or copy it and change the numbers.</p>
<div class="editor" style="max-width:44em"><pre>${coloured(USE)}</pre></div></header>
<div class="overview" style="margin-top:30px">${pieces.map(s => `<div class="sheet"><h2><a href="${piecePage(s.id)}">${esc(s.name)}</a></h2><p>${esc(s.line)}</p><ul class="prints old">${s.pieces.map(print).join("")}</ul></div>`).join("\n")}</div></div>` }));

// ─── for search engines, and for addresses that no longer exist ──────────────────────────────────────────────────────
fs.writeFileSync(docs + "sitemap.xml", `<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n${Object.keys(PAGES).map(f => `<url><loc>${url(f)}</loc></url>`).join("\n")}\n</urlset>\n`);
fs.writeFileSync(docs + "robots.txt", `User-agent: *\nAllow: /\n\nSitemap: ${SITE}/sitemap.xml\n`);
fs.writeFileSync(docs + "404.html", page({ file: "404.html", here: "", body: `<script>{ const to = ${JSON.stringify(OLD)}[location.pathname.split("/").pop().replace(/\\.html$/, "")]; if (to) location.replace("/" + to + ".html" + location.hash); } // pages that were renamed</script>
<div class="page"><header class="intro"><h1>Not here</h1><p class="lead">There is no page at this address. It may have been renamed, or the link has a mistake in it.</p><p class="go"><a href="algorithms.html">See the sixty algorithms</a><a href="pieces.html">119 ready-made pieces</a></p></header></div>` }));
for (const f of Object.keys(PAGES)) for (const g of [docs + f, docs + picture(f)]) if (!fs.existsSync(g)) console.warn("missing:", g.slice(docs.length), g.endsWith(".jpg") ? "(node pages/cards.mjs makes it)" : "");
console.log("wrote", ENTRIES.length, "algorithms and", pieces.reduce((n, s) => n + s.pieces.length, 0), "pieces");
