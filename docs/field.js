/* What stands behind the name on the first page: rows of small strokes, each of them a body. When a wave comes by it hops
   (the law of M4) and swings itself out (C7), a little later the further away it stands. The words of the house are
   written in the strokes. The graphics card draws all of it; the processor only says where a wave began, and when. */
(() => {
"use strict";
const canvas = document.querySelector(".hero .field"), gl = canvas?.getContext("webgl", { antialias: false, powerPreference: "low-power" });
if (!gl) return;
const calm = matchMedia("(prefers-reduced-motion: reduce)").matches, WORDS_OF_THE_HOUSE = "Yes, let’s go.", LETTER = 13.4, WAVES = 6;
const shader = (kind, text) => { const s = gl.createShader(kind); gl.shaderSource(s, text); gl.compileShader(s); if (!gl.getShaderParameter(s, gl.COMPILE_STATUS)) throw Error(gl.getShaderInfoLog(s)); gl.attachShader(program, s); };
const program = gl.createProgram();
shader(gl.VERTEX_SHADER, "attribute vec2 at; void main() { gl_Position = vec4(at, 0.0, 1.0); }");
shader(gl.FRAGMENT_SHADER, `precision highp float;
uniform vec2 size, grid; uniform float sharp, cell, now, ground; uniform vec4 waves[${WAVES}]; uniform sampler2D words; uniform vec3 ink, warm; uniform vec2 faint;
void main() {
  vec2 p = vec2(gl_FragCoord.x / sharp, size.y - gl_FragCoord.y / sharp);
  float seen = 0.0, heat = 0.0, sides = smoothstep(0.0, 0.12, p.x / size.x) * smoothstep(1.0, 0.88, p.x / size.x);
  for (int row = 0; row < 3; row++) { // a stroke that hops is drawn in the rows above its own
    vec2 id = floor(p / cell) + vec2(0.0, float(row)), foot = (id + vec2(0.5, 0.92)) * cell;
    float word = texture2D(words, (id + 0.5) / grid).a, up = 0.0, lean = 0.0, lit = 0.0, hot = 0.0;
    for (int i = 0; i < ${WAVES}; i++) {
      vec4 w = waves[i]; // x, y, when it began, how strong
      float far = distance(foot, w.xy), age = now - w.z - far / (size.x * 0.24 + 170.0);
      if (w.w <= 0.0 || age <= 0.0) continue;
      float s = w.w * (w.w > 1.0 ? exp(-far / 420.0) : 1.0), t = age / 0.46, after = max(0.0, age - 0.46);
      up += s * step(t, 1.0) * 4.0 * t * (1.0 - t);
      lean += s * 0.75 * exp(-after * 3.4) * sin(after * 13.0);
      lit += s * exp(-age / mix(0.55, 2.6, word));
      hot += s * exp(-age / 0.16);
    }
    vec2 q = p - foot + vec2(0.0, min(up, 1.6) * cell * 0.95);
    float c = cos(lean), n = sin(lean); q = mat2(c, n, -n, c) * q;
    float d = length(q - vec2(0.0, clamp(q.y, -cell * 0.56, 0.0))) - cell * mix(0.065, 0.085, word), on = clamp(0.5 - d * sharp, 0.0, 1.0);
    float a = on * mix(sides, 1.0, word) * (mix(faint.x, faint.y, word) + min(lit, 1.4) * mix(0.24, 0.17, word));
    if (a > seen) { seen = a; heat = min(hot, 1.0) * 0.5; }
  }
  float edge = smoothstep(30.0, 90.0, p.y) * smoothstep(ground, ground - 46.0, p.y);
  float a = seen * edge; gl_FragColor = vec4(mix(ink, warm, heat) * a, a);
}`);
gl.linkProgram(program); gl.useProgram(program);
gl.bindBuffer(gl.ARRAY_BUFFER, gl.createBuffer()); gl.bufferData(gl.ARRAY_BUFFER, new Float32Array([-1, -1, 3, -1, -1, 3]), gl.STATIC_DRAW);
gl.enableVertexAttribArray(0); gl.bindAttribLocation(program, 0, "at"); gl.vertexAttribPointer(gl.getAttribLocation(program, "at"), 2, gl.FLOAT, false, 0, 0);
const at = name => gl.getUniformLocation(program, name), waves = new Float32Array(WAVES * 4);
gl.bindTexture(gl.TEXTURE_2D, gl.createTexture());
for (const [k, v] of [[gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE], [gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE], [gl.TEXTURE_MIN_FILTER, gl.NEAREST], [gl.TEXTURE_MAG_FILTER, gl.NEAREST]]) gl.texParameteri(gl.TEXTURE_2D, k, v);

let wide = 0, high = 0, ground = 0, now = 0, last = 0, next = 1.6, slot = 0, seen = false, going = false;
function lay() { // one point of a tiny picture for every stroke
  const r = canvas.getBoundingClientRect(), sharp = Math.min(2, devicePixelRatio || 1); wide = r.width; high = r.height; if (!wide) return;
  canvas.width = Math.round(wide * sharp); canvas.height = Math.round(high * sharp);
  const paper = document.createElement("canvas"), pen = paper.getContext("2d", { willReadFrequently: true }), font = `600 ${LETTER}px Unbounded`; pen.font = font;
  const long = pen.measureText(WORDS_OF_THE_HOUSE).width, side = Math.max(18, Math.min(36, wide * 0.05)), room = Math.max(0, (wide - 1480) / 2) + side, cell = Math.max(2.7, Math.min(6.6, (wide - 2 * side) / (long + 2)));
  const cols = Math.ceil(wide / cell), rows = Math.ceil(high / cell); paper.width = cols; paper.height = rows;
  pen.font = font; pen.fillText(WORDS_OF_THE_HOUSE, Math.round((wide - room) / cell - long), Math.round(Math.max(56 + cell * LETTER * 1.1, high * 0.255) / cell));
  gl.pixelStorei(gl.UNPACK_PREMULTIPLY_ALPHA_WEBGL, false); gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, gl.RGBA, gl.UNSIGNED_BYTE, paper);
  gl.viewport(0, 0, canvas.width, canvas.height); gl.uniform2f(at("size"), wide, high); gl.uniform2f(at("grid"), cols, rows); gl.uniform1f(at("sharp"), sharp); gl.uniform1f(at("cell"), cell);
}
function colour() {
  const css = getComputedStyle(document.documentElement), of = name => { const h = css.getPropertyValue(name).trim(); return [1, 3, 5].map(i => parseInt(h.slice(i, i + 2), 16) / 255); }, light = document.documentElement.dataset.theme === "light";
  gl.uniform3f(at("ink"), ...of("--dim")); gl.uniform3f(at("warm"), ...of("--trace")); gl.uniform2f(at("faint"), ...(light ? [0.12, 0.3] : [0.1, 0.27]));
}
function draw() { gl.uniform1f(at("now"), now); gl.uniform1f(at("ground"), ground || high * 0.6); gl.uniform4fv(at("waves"), waves); gl.drawArrays(gl.TRIANGLES, 0, 3); }
function wave(x, y, strength = 1, wait = 0) { waves.set([x, y, now + wait, strength], slot * 4); slot = (slot + 1) % WAVES; }
function frame(t) {
  now += Math.min(0.1, last ? (t - last) / 1000 : 1 / 60); last = t;
  if (now >= next) { next = now + 9; for (const beat of [0, 0.62]) wave(-60, ground || high * 0.6, 0.8, beat); } // go, go
  draw(); going = seen && !document.hidden && !calm; if (going) requestAnimationFrame(frame); else last = 0;
}
const wake = () => { if (!going && seen && !calm) { going = true; requestAnimationFrame(frame); } };
Promise.race([document.fonts?.load("600 14px Unbounded", WORDS_OF_THE_HOUSE) ?? Promise.resolve(), new Promise(r => setTimeout(r, 2500))]).then(() => {
  lay(); colour(); draw();
  new ResizeObserver(() => { lay(); draw(); }).observe(canvas);
  new IntersectionObserver(([e]) => { seen = e.isIntersecting; wake(); }).observe(canvas);
  document.addEventListener("visibilitychange", wake); document.addEventListener("theme", () => { colour(); draw(); });
});
window.FIELD = { wave: (x, y) => { if (!calm) wave(x, y, 1.6); }, stand: y => { ground = y; draw(); }, at: seconds => { now = seconds; draw(); } };
})();
