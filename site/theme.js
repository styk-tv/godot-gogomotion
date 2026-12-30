/* Dark or light, chosen with the button in the bar and remembered. Loaded in the head, so that no page flashes in the
   other one first. Whoever draws by hand listens for "theme" on the document. */
(() => {
"use strict";
const root = document.documentElement, kept = () => { try { return localStorage.getItem("theme"); } catch { return null; } };
function put(light) {
  root.dataset.theme = light ? "light" : "dark";
  document.querySelector("meta[name=theme-color]")?.setAttribute("content", light ? "#DFE3E6" : "#0A0B0D");
  document.querySelector(".theme")?.setAttribute("aria-pressed", light);
  document.dispatchEvent(new Event("theme"));
}
window.THEME = { get light() { return root.dataset.theme === "light"; }, of: path => root.dataset.theme === "light" ? path.replace("plates/", "plates/light/") : path }; // the films of the catalog exist twice
put(kept() === "light");
document.addEventListener("DOMContentLoaded", () => {
  put(root.dataset.theme === "light");
  document.querySelector(".theme").onclick = () => { const light = root.dataset.theme !== "light"; put(light); try { localStorage.setItem("theme", light ? "light" : "dark"); } catch { /* a page from a file may not remember */ } };
});
})();
