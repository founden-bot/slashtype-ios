/* The window behind Slashtype in Safari's page menu: the app's snippets, to find one and put it where the cursor is. */
(() => {
  "use strict";
  const api = globalThis.browser ?? globalThis.chrome;
  const { t, translate } = globalThis.SlashtypeWords;
  const $ = (id) => document.getElementById(id);
  let snippets = [];

  const plain = (text) => String(text).normalize("NFD").replace(/\p{M}/gu, "").toLowerCase();

  function draw() {
    const query = plain($("search").value.trim());
    const found = snippets.filter((s) => plain(`${s.keyword} ${s.name} ${s.text}`).includes(query));
    $("list").replaceChildren(...found.map((s) => {
      const [row, button, keyword, name] = ["li", "button", "span", "span"].map((tag) => document.createElement(tag));
      keyword.className = "keyword";
      name.className = "name";
      keyword.dir = name.dir = "auto";
      keyword.textContent = s.keyword;
      name.textContent = String(s.name || s.text).replace(/\s+/g, " ").slice(0, 90);
      button.append(keyword, name);
      button.addEventListener("click", () => void choose(s));
      row.append(button);
      return row;
    }));
    $("none").hidden = found.length > 0;
    $("none").textContent = t(snippets.length ? "noMatch" : "emptyLibrary");
  }

  /** The page takes it into the field the cursor is in (content.js, takeChosen); where there is none it is copied. */
  async function choose({ keyword, text }) {
    const until = Date.now() + 1000;
    const [tab] = await api.tabs.query({ active: true, currentWindow: true });
    const answer = await Promise.race([
      api.tabs.sendMessage(tab.id, { type: "slashtype:insert", keyword, pass: crypto.getRandomValues(new Uint32Array(4)).join("-"), until }).catch(() => null),
      new Promise((resolve) => setTimeout(() => resolve(null), 1200)),
    ]);
    if (answer?.inserted === true) return window.close();
    let copied = false;
    try { await navigator.clipboard.writeText(text.replace(/\{cursor\}/g, "")); copied = true; } catch { /* said below */ }
    $("said").textContent = t(copied ? "copied" : "clickFirst", keyword);
    $("said").hidden = false;
  }

  async function show() {
    const stored = await api.storage.local.get(["library", "expand", "offer"]);
    snippets = stored.library?.snippets ?? [];
    $("expand").checked = stored.expand !== false;
    $("offer").checked = stored.offer !== false;
    draw();
  }

  translate();
  $("search").addEventListener("input", draw);
  for (const key of ["expand", "offer"]) $(key).addEventListener("change", () => void api.storage.local.set({ [key]: $(key).checked }));
  show().then(() => api.runtime.sendMessage({ type: "slashtype:read" })).then(show, () => {});
})();
