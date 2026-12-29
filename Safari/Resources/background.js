/* Slashtype in Safari on an iPhone or iPad: keeps the snippets the app has on this device where the page script
 * (content.js) reads them, this extension's own storage. They come from the app itself (SafariHandler.swift), never from
 * the internet, and nothing here sends anything anywhere. */
"use strict";
const api = globalThis.browser ?? globalThis.chrome;

let reading = null;
/** Reads the app's snippets, once for however many pages ask at the same moment. */
function read() {
  reading ??= (async () => {
    try {
      const answer = await api.runtime.sendNativeMessage("co.slashtype.ios", { type: "library" });
      if (!Array.isArray(answer?.snippets)) return false;
      const { library } = await api.storage.local.get("library");
      if (JSON.stringify(library?.snippets) !== JSON.stringify(answer.snippets)) await api.storage.local.set({ library: { snippets: answer.snippets } });
      return true;
    } catch {
      return false;
    } finally {
      reading = null;
    }
  })();
  return reading;
}

api.runtime.onInstalled.addListener(() => void read());
api.runtime.onStartup?.addListener(() => void read());
api.runtime.onMessage.addListener((message, _sender, sendResponse) => {
  if (message?.type !== "slashtype:read") return undefined;
  read().then((done) => sendResponse({ done }));
  return true;
});
