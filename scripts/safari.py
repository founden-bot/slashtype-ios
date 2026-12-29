#!/usr/bin/env python3
"""Fills Safari/Resources from Slashtype's browser extension (github.com/founden-bot/slashtype-browser-extension), so a
keyword follows the same rules and says the same words here: rules.js, content.js and i18n.js as they are, and the few
messages the window in Safari shows, in every language. Run it after a change there:

    scripts/safari.py <the extension's folder, the one with _locales>
"""
import json, pathlib, re, shutil, sys
source, here = pathlib.Path(sys.argv[1]), pathlib.Path(__file__).resolve().parent.parent
out = here / "Safari/Resources"
KEYS = "search snippetsList expandToggle offerToggle emptyLibrary noMatch copied clickFirst".split()
for name in ("rules.js", "content.js", "i18n.js"): shutil.copyfile(source / name, out / name)
languages = {}
for file in sorted((source / "_locales").glob("*/messages.json")):
    theirs, language = json.loads(file.read_text("utf-8")), file.parent.name
    # Its last sentence says that no account is needed; Safari takes at most 112 characters.
    said = re.split(r"(?<=[.。])\s*", theirs["extDescription"]["message"].strip())
    text = theirs["extDescription"]["message"].strip()
    if len(text) > 112: text = " ".join([x for x in said if x][:-1])
    if len(text) > 112: text = (cut := text.split(": ", 1)[1])[0].upper() + cut[1:] # without the words "Text expander" before it
    assert 0 < len(text) <= 112, (language, text)
    words = {"about": {"message": text}, "locale": {"message": language}} | {k: {"message": theirs[k]["message"]} for k in KEYS}
    # Safari looks for the phone's own language and region, then the language alone.
    for name in [language] + {"no": ["nb"], "pt_BR": ["pt"], "zh_CN": ["zh"], "zh_TW": ["zh_HK"]}.get(language, []):
        folder = out / "_locales" / name
        folder.mkdir(parents=True, exist_ok=True)
        (folder / "messages.json").write_text(json.dumps(words, ensure_ascii=False, indent=1) + "\n", "utf-8")
    languages[language] = len(text)
version = re.search(r'MARKETING_VERSION: "([\d.]+)"', (here / "project.yml").read_text("utf-8"))[1]
icons = {str(size): f"icons/icon-{size}.png" for size in (48, 96, 128, 256)}
(out / "manifest.json").write_text(json.dumps({
    "manifest_version": 3, "name": "Slashtype", "description": "__MSG_about__", "version": version, "default_locale": "en",
    "icons": icons, "action": {"default_popup": "popup.html", "default_title": "Slashtype", "default_icon": icons},
    "background": {"scripts": ["background.js"], "persistent": False},  # Apple refuses the app without this (90849)
    "content_scripts": [
        {"matches": ["http://*/*", "https://*/*"], "js": ["rules.js", "content.js"], "all_frames": True, "match_about_blank": True, "run_at": "document_idle"},
        {"matches": ["http://*/*", "https://*/*"], "js": ["fresh.js"], "run_at": "document_idle"}],
    "permissions": ["storage", "nativeMessaging"]}, indent=2) + "\n", "utf-8")
print(len(languages), "languages, descriptions of", min(languages.values()), "to", max(languages.values()), "characters")
