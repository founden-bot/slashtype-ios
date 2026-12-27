/* Asks for the app's snippets when a page opens and when the person comes back to it, say from the app where they just
 * added one. */
(() => {
  "use strict";
  const api = globalThis.browser ?? globalThis.chrome;
  if (window !== window.top) return;
  const ask = () => {
    if (document.visibilityState === "visible") api.runtime.sendMessage({ type: "slashtype:read" }).catch(() => {});
  };
  document.addEventListener("visibilitychange", ask);
  ask();
})();
