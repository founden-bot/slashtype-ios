/* The page script in Safari's own engine, set up as an iPhone (a stand-in for the extension's storage): keywords typed in
 * the page of UITests/Page, and the window of the page menu. About five seconds; testS_Safari tries the real thing.
 *   PLAYWRIGHT=<path to playwright-core> node Safari/check.mjs [folder for the pictures]   (needs its "webkit" browser) */
import { createRequire } from "node:module"; import fs from "node:fs"; import http from "node:http";
const require = createRequire(import.meta.url); const { webkit, devices } = require(process.env.PLAYWRIGHT || "playwright-core");
const D = new URL("./Resources/", import.meta.url).pathname, page0 = fs.readFileSync(new URL("../UITests/Page/form.html", import.meta.url).pathname);
const srv = http.createServer((q, r) => { r.setHeader("content-type", "text/html"); r.end(page0); }).listen(0); const port = srv.address().port;
const b = await webkit.launch(); const c = await b.newContext({ ...devices["iPhone 15 Pro"] });
const lib = { snippets: [
 { keyword: "/addr", name: "Home address", text: "48 Maple Street, Apt 3\nPortland, OR 97205" }, { keyword: "/late", name: "Running late", text: "Running about 10 minutes late, sorry!" },
 { keyword: "/mo", name: "Month", text: "This month" }, { keyword: "/monitor", name: "Monitor", text: "A monitor" }, { keyword: "/reply", name: "Reply", text: "Dear [name], see you [day]." }, { keyword: "/Work", name: "Work", text: "Office" }] };
await c.addInitScript((lib) => {
  const store = { library: lib };
  globalThis.browser = { runtime: { getURL: () => "safari-web-extension://x/", onMessage: { addListener: (f) => { globalThis.__msg = f; } }, sendMessage: async () => ({}) },
    storage: { local: { get: async () => structuredClone(store), set: async (o) => Object.assign(store, o) }, onChanged: { addListener() {} } } };
  Object.defineProperty(navigator, "maxTouchPoints", { get: () => 5 });
}, lib);
const p = await c.newPage(); p.on("pageerror", (e) => console.log("PAGEERROR", e.message));
let bad = 0; const is = (what, got, want) => { const ok = got === want; if (!ok) bad++; console.log(ok ? "right" : "WRONG", what, ok ? "" : JSON.stringify(got) + " wanted " + JSON.stringify(want)); };
const fresh = async () => { await p.goto(`http://127.0.0.1:${port}/`); await p.addScriptTag({ path: D + "rules.js" }); await p.addScriptTag({ path: D + "content.js" }); await p.waitForTimeout(100); };
const type = async (sel, text) => { await p.locator(sel).tap(); await p.keyboard.type(text, { delay: 25 }); await p.waitForTimeout(150); };
const val = (sel) => p.locator(sel).evaluate((e) => e.value ?? e.innerText);
const A = lib.snippets[0].text;
await fresh(); await type("#one", "I am /late"); is("one line", await val("#one"), "I am Running about 10 minutes late, sorry!");
await type("#more", "/addr"); is("more lines", await val("#more"), A);
await type("#rich", "/addr"); is("rich text", (await val("#rich")).replace(/\n+/g, "\n"), A);
await fresh(); await type("#one", "/Late"); is("a capital the keyboard made", await val("#one"), "Running about 10 minutes late, sorry!");
await fresh(); await type("#more", "/Addr"); is("the same in more lines", await val("#more"), A);
await fresh(); await type("#rich", "/Addr"); is("the same in rich text", (await val("#rich")).replace(/\n+/g, "\n"), A);
await fresh(); await type("#one", "/Mo "); is("a waiting keyword with a capital", await val("#one"), "This month ");
await fresh(); await type("#one", "/Work"); is("a keyword kept with a capital", await val("#one"), "Office");
await fresh(); await type("#one", "/work"); is("which is not its small one", await val("#one"), "/work");
await fresh(); await type("#one", "src/Late"); is("a path stays", await val("#one"), "src/Late");
await fresh(); await type("#more", "/Reply"); await p.keyboard.type("Ann"); await p.waitForTimeout(80); is("a blank is typed over", await val("#more"), "Dear Ann, see you [day].");
await fresh(); await type("#one", "/m"); await p.screenshot({ path: (process.argv[2] || ".") + "/offers.png" });
const box = await p.locator("#one").boundingBox(); await p.touchscreen.tap(box.x + 60, box.y + box.height + 26); await p.waitForTimeout(200); is("a tap on an offer", await val("#one"), "This month");
// chosen in the window
await fresh(); await p.locator("#one").tap(); await p.keyboard.type("Hi "); 
const ins = await p.evaluate(() => new Promise((r) => { globalThis.__msg({ type: "slashtype:insert", keyword: "/late", pass: "x", until: Date.now() + 1000 }, {}, r); })); await p.waitForTimeout(300);
is("chosen in the window", (await val("#one")) + ins.inserted, "Hi Running about 10 minutes late, sorry!true");
// the window itself
await c.addInitScript((words) => { browser.i18n = { getMessage: (k, s = []) => (words[k]?.message ?? "").replace(/\$(\d)/g, (_, n) => s[n - 1] ?? "") }; browser.tabs = { query: async () => [{ id: 1 }], sendMessage: async () => null }; }, JSON.parse(fs.readFileSync(D + "_locales/de/messages.json")));
const q = await c.newPage(); q.on("pageerror", (e) => console.log("PAGEERROR", e.message));
await q.route("http://ext.test/**", (r) => { const f = D + new URL(r.request().url()).pathname.slice(1); r.fulfill({ body: fs.readFileSync(f), contentType: f.endsWith("html") ? "text/html" : f.endsWith("css") ? "text/css" : "text/javascript" }); });
await q.goto("http://ext.test/popup.html"); await q.waitForTimeout(300); await q.screenshot({ path: (process.argv[2] || ".") + "/popup.png" });
await q.locator("#search").fill("late"); is("the window's search", await q.locator("li").count(), 1);
await q.locator("li button").tap(); await q.waitForTimeout(1500); is("the window says so when no field takes it", (await q.locator("#said").innerText()).length > 0, true);
console.log("end,", bad, "wrong"); await b.close(); srv.close(); process.exit(bad ? 1 : 0);
