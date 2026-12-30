/* The pictures of the catalog play when they are pointed at, the wide film when it is on the screen. */
(() => {
"use strict";
const calm = matchMedia("(prefers-reduced-motion: reduce)").matches;
for (const a of document.querySelectorAll(".prints a")) {
  const film = a.querySelector("video"); if (!film) continue;
  const go = () => { const of = THEME.of(film.dataset.src); if (film.dataset.of !== of) { film.preload = "auto"; film.src = film.dataset.of = of; } film.onplaying = () => film.classList.add("on"); film.play().catch(() => {}); }, stop = () => { film.pause(); film.classList.remove("on"); };
  a.addEventListener("pointerenter", e => { if (e.pointerType !== "touch") go(); }); a.addEventListener("pointerleave", stop); a.addEventListener("focus", go); a.addEventListener("blur", stop);
}
for (const film of document.querySelectorAll(".wave video")) {
  let near = false; const show = () => { film.poster = THEME.of(film.dataset.poster); const of = THEME.of(film.dataset.src); if (!near || calm) { film.pause(); return; } if (film.dataset.of !== of) { const t = film.currentTime; film.preload = "auto"; film.src = film.dataset.of = of; film.onloadedmetadata = () => { film.currentTime = t; }; } film.play().catch(() => {}); };
  show(); new IntersectionObserver(([e]) => { near = e.isIntersecting; show(); }, { rootMargin: "200px" }).observe(film); document.addEventListener("theme", show);
}
})();
