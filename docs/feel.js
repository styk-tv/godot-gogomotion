// Films are loaded and play only while their card is on or near the screen.
const $ = id => document.getElementById(id);
let running = !matchMedia("(prefers-reduced-motion: reduce)").matches, speed = 1;
const cards = [...document.querySelectorAll("article")].map(box => ({ box, film: box.querySelector("video"), slide: box.querySelector("input"), near: false, held: false }));

function play(c) {
  c.film.playbackRate = speed;
  if (running && c.near && !c.held) c.film.play().catch(() => {}); else c.film.pause();
}
function show(c) {
  if (c.near && !c.film.src) c.film.src = c.film.dataset.src;
  if (!c.near && c.film.src) { c.film.removeAttribute("src"); c.film.load(); } // its still is there again
  play(c);
}
const watch = new IntersectionObserver(list => { for (const e of list) { const c = cards.find(c => c.box === e.target); c.near = e.isIntersecting; show(c); } }, { rootMargin: "120px" });
for (const c of cards) {
  c.film.onloadedmetadata = () => play(c);
  c.slide.oninput = () => { c.held = true; c.film.pause(); if (c.film.readyState) c.film.currentTime = Math.min(c.slide.value / 1000 * c.film.duration, c.film.duration - 0.001); };
  watch.observe(c.box);
}
(function tick() {
  for (const c of cards) if (c.near && !c.held && c.film.duration) c.slide.value = c.film.currentTime / c.film.duration * 1000;
  requestAnimationFrame(tick);
})();

function press() {
  $("run").textContent = running ? "Pause" : "Play";
  for (const b of document.querySelectorAll("[data-speed]")) b.setAttribute("aria-pressed", +b.dataset.speed === speed);
  for (const c of cards) { c.held = false; play(c); }
}
$("run").onclick = () => { running = !running; press(); };
for (const b of document.querySelectorAll("[data-speed]")) b.onclick = () => { speed = +b.dataset.speed; running = true; press(); };
press();
