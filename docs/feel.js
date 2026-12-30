// The ready-made pieces. A film is loaded, and plays, only while its card is on or near the screen.
(() => {
"use strict";
const calm = matchMedia("(prefers-reduced-motion: reduce)").matches, buttons = document.querySelectorAll("[data-speed]");
let speed = 1, going = false;
const cards = [...document.querySelectorAll(".card")].map(box => ({ box, film: box.querySelector("video"), bar: box.querySelector("input"), near: false, held: calm }));

function sync(c) {
  if (c.near && !c.film.src) { c.film.preload = "auto"; c.film.src = c.film.dataset.src; }
  if (!c.near && c.film.src) { c.film.removeAttribute("src"); c.film.load(); } // its still is there again
  c.film.playbackRate = speed;
  if (c.near && !c.held && !document.hidden) { c.film.play().catch(() => {}); if (!going) { going = true; requestAnimationFrame(follow); } } else c.film.pause();
}
function follow() {
  let any = false;
  for (const c of cards) if (c.near && !c.held) { any = true; if (c.film.duration) show(c, c.film.currentTime / c.film.duration); }
  going = any; if (any) requestAnimationFrame(follow);
}
const show = (c, x) => { c.bar.value = x * 1000; c.bar.style.setProperty("--at", x * 100 + "%"); };

const watch = new IntersectionObserver(list => { for (const e of list) { const c = cards.find(c => c.box === e.target); c.near = e.isIntersecting; sync(c); } }, { rootMargin: "120px" });
for (const c of cards) {
  c.film.onloadedmetadata = () => sync(c);
  c.film.onclick = () => { c.held = !c.held; sync(c); };
  c.bar.oninput = () => { c.held = true; sync(c); const x = c.bar.value / 1000; show(c, x); if (c.film.readyState) c.film.currentTime = Math.min(x * c.film.duration, c.film.duration - 0.001); };
  watch.observe(c.box);
}
for (const b of buttons) b.onclick = () => { speed = +b.dataset.speed; for (const o of buttons) o.setAttribute("aria-pressed", o === b); for (const c of cards) { c.held = false; sync(c); } };
document.addEventListener("visibilitychange", () => cards.forEach(sync));
})();
