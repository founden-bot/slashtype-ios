#!/usr/bin/env python3
"""The App Store page for Airbnb, Vrbo, and Booking.com short-term rental hosts: a custom product page of its own
address (f1dcbee2-9488-4965-a1fe-c4bace333726), with the words and pictures of hosts.json, beside the app's ordinary page.

  hosts.py page <dir>     the page, its words in every language, its pictures from <dir>/<store language>/, its search words
  hosts.py ipad           the iPad pictures Apple asks of every page: those of the version on sale, language by language
  hosts.py submit         hands it to App Review, on its own (a version in review is not touched)
  hosts.py state          what Apple holds, and the page's address
"""
import json, os, sys, urllib.request
from concurrent.futures import ThreadPoolExecutor
import asc
from asc import APP, HERE, call, make, patch, rel, upload

NAME = "Short-term rental host replies"
WORDS = json.load(open(os.path.join(HERE, "hosts.json")))
STORES = {
    "en": ["en-US", "en-GB", "en-AU", "en-CA"],
    "de": ["de-DE"],
    "fr": ["fr-FR"],
    "nl": ["nl-NL"],
    "it": ["it"],
    "es": ["es-ES", "es-MX"],
}
LANGUAGE = {store: l for l, stores in STORES.items() for store in stores}
# Unclaimed keywords from the app's live searchKeywords (distinct from sellers.py's assigned words).
SEARCH = {
    "en": ["phrases", "note"],
    "de": ["phrasen", "schnelltext"],
    "fr": ["phrases", "extraits"],
    "nl": ["zinnen", "sneltekst"],
    "it": ["frasi", "appunti"],
    "es": ["frases", "fragmentos"],
}

def held():
    return next((p for p in call("GET", f"v1/apps/{APP}/appCustomProductPages")["data"] if p["attributes"]["name"] == NAME), None)

def newest(page):
    return max(call("GET", f"v1/appCustomProductPages/{page}/appCustomProductPageVersions")["data"], key=lambda v: int(v["attributes"]["version"] or 0))

def page(folder):
    p = held()
    if not p:
        p = call("POST", "v1/appCustomProductPages", {
            "data": {
                "type": "appCustomProductPages",
                "attributes": {"name": NAME},
                "relationships": {
                    "app": rel("apps", APP),
                    "appCustomProductPageVersions": {"data": [{"type": "appCustomProductPageVersions", "id": "${v}"}]},
                },
            },
            "included": [
                {
                    "type": "appCustomProductPageVersions",
                    "id": "${v}",
                    "relationships": {"appCustomProductPageLocalizations": {"data": [{"type": "appCustomProductPageLocalizations", "id": "${l}"}]}},
                },
                {
                    "type": "appCustomProductPageLocalizations",
                    "id": "${l}",
                    "attributes": {"locale": "en-US", "promotionalText": WORDS["en"]["promo"]},
                },
            ],
        })["data"]
    v = newest(p["id"])
    if v["attributes"]["state"] not in ("PREPARE_FOR_SUBMISSION", "REJECTED"):
        v = make("appCustomProductPageVersions", {}, {"appCustomProductPage": rel("appCustomProductPages", p["id"])})
    print("page", p["id"], "version", v["attributes"]["version"], v["attributes"]["state"], flush=True)
    there = {l["attributes"]["locale"]: l["id"] for l in call("GET", f"v1/appCustomProductPageVersions/{v['id']}/appCustomProductPageLocalizations?limit=50")["data"]}

    def one(store):
        words = WORDS[LANGUAGE[store]]
        if store in there:
            patch("appCustomProductPageLocalizations", there[store], {"promotionalText": words["promo"]})
        else:
            there[store] = make(
                "appCustomProductPageLocalizations",
                {"locale": store, "promotionalText": words["promo"]},
                {"appCustomProductPageVersion": rel("appCustomProductPageVersions", v["id"])},
            )["id"]
        l, done = there[store], ["words"]
        where = os.path.join(folder, STORES[LANGUAGE[store]][0])
        names = sorted(f for f in os.listdir(where) if f.endswith(".jpg")) if os.path.isdir(where) else []
        if names:
            sets = {s["attributes"]["screenshotDisplayType"]: s["id"] for s in call("GET", f"v1/appCustomProductPageLocalizations/{l}/appScreenshotSets")["data"]}
            s = sets.get("APP_IPHONE_67") or make("appScreenshotSets", {"screenshotDisplayType": "APP_IPHONE_67"}, {"appCustomProductPageLocalization": rel("appCustomProductPageLocalizations", l)})["id"]
            for old in call("GET", f"v1/appScreenshotSets/{s}/appScreenshots")["data"]:
                call("DELETE", f"v1/appScreenshots/{old['id']}")
            ids = []
            for name in names:
                data = open(os.path.join(where, name), "rb").read()
                ids.append(upload("appScreenshots", {"attributes": {"fileName": name, "fileSize": len(data)}, "relationships": {"appScreenshotSet": rel("appScreenshotSets", s)}}, data))
            call("PATCH", f"v1/appScreenshotSets/{s}/relationships/appScreenshots", {"data": [{"type": "appScreenshots", "id": i} for i in ids]})
            done.append(f"{len(ids)} pictures")
        known = {k["id"] for k in call("GET", f"v1/apps/{APP}/searchKeywords?filter[locale]={store}&filter[platform]=IOS&limit=200")["data"]}
        want = [k for k in SEARCH[LANGUAGE[store]] if k in known]
        has = {k["id"] for k in call("GET", f"v1/appCustomProductPageLocalizations/{l}/searchKeywords?limit=200")["data"]}
        added_kw = []
        for k in want:
            if k in has:
                added_kw.append(k)
                continue
            res = call("POST", f"v1/appCustomProductPageLocalizations/{l}/relationships/searchKeywords", {"data": [{"type": "appKeywords", "id": k}]}, ok=(409, 422))
            if not res.get("error"):
                added_kw.append(k)
        return f"{store}: {', '.join(done)}, search words {added_kw}"

    with ThreadPoolExecutor(3) as pool:
        for line in pool.map(one, LANGUAGE):
            print(line, flush=True)

def ipad(kind="APP_IPAD_PRO_3GEN_129"):
    sale = next(v for v in call("GET", f"v1/apps/{APP}/appStoreVersions?filter[platform]=IOS&limit=10")["data"] if v["attributes"]["appVersionState"] == "READY_FOR_DISTRIBUTION")
    theirs = {l["attributes"]["locale"]: l["id"] for l in call("GET", f"v1/appStoreVersions/{sale['id']}/appStoreVersionLocalizations?limit=50")["data"]}
    def pictures(owner, id):
        s = next((s["id"] for s in call("GET", f"v1/{owner}/{id}/appScreenshotSets")["data"] if s["attributes"]["screenshotDisplayType"] == kind), None)
        return s, call("GET", f"v1/appScreenshotSets/{s}/appScreenshots")["data"] if s else []
    def one(l):
        store = l["attributes"]["locale"]
        if store not in theirs:
            return f"{store}: not a language of the version on sale"
        s, there = pictures("appCustomProductPageLocalizations", l["id"])
        if there:
            return f"{store}: has {len(there)}"
        source = pictures("appStoreVersionLocalizations", theirs[store])[1]
        if not source:
            return f"{store}: none of its own on sale either"
        s = s or make("appScreenshotSets", {"screenshotDisplayType": kind}, {"appCustomProductPageLocalization": rel("appCustomProductPageLocalizations", l["id"])})["id"]
        for n, x in enumerate(source, 1):
            a = x["attributes"]["imageAsset"]
            data = urllib.request.urlopen(a["templateUrl"].format(w=a["width"], h=a["height"], f="jpg"), timeout=50).read()
            upload("appScreenshots", {"attributes": {"fileName": f"ipad-{n:02d}.jpg", "fileSize": len(data)}, "relationships": {"appScreenshotSet": rel("appScreenshotSets", s)}}, data)
        return f"{store}: {len(source)} iPad pictures"
    with ThreadPoolExecutor(5) as pool:
        for line in pool.map(one, call("GET", f"v1/appCustomProductPageVersions/{newest(held()['id'])['id']}/appCustomProductPageLocalizations?limit=50")["data"]):
            print(line, flush=True)

def submit():
    v = newest(held()["id"])
    waiting = [r for r in call("GET", f"v1/reviewSubmissions?filter[app]={APP}&filter[platform]=IOS")["data"] if r["attributes"]["state"] == "READY_FOR_REVIEW"]
    sub = waiting[0]["id"] if waiting else make("reviewSubmissions", {"platform": "IOS"}, {"app": rel("apps", APP)})["id"]
    call("POST", "v1/reviewSubmissionItems", {
        "data": {
            "type": "reviewSubmissionItems",
            "relationships": {
                "reviewSubmission": rel("reviewSubmissions", sub),
                "appCustomProductPageVersion": rel("appCustomProductPageVersions", v["id"]),
            },
        }
    })
    print("submitted:", patch("reviewSubmissions", sub, {"submitted": True})["data"]["attributes"]["state"], "submission:", sub)

def state():
    p = held()
    if not p:
        return print("no page yet")
    print(p["attributes"])
    for v in call("GET", f"v1/appCustomProductPages/{p['id']}/appCustomProductPageVersions")["data"]:
        print("version", v["attributes"])
    v = newest(p["id"])
    def one(l):
        def of(kind):
            return [
                (x["attributes"].get("videoDeliveryState") or x["attributes"]["assetDeliveryState"] or {}).get("state")
                for s in call("GET", f"v1/appCustomProductPageLocalizations/{l['id']}/{kind}Sets")["data"]
                for x in call("GET", f"v1/{kind}Sets/{s['id']}/{kind}s")["data"]
            ]
        words = [k["id"] for k in call("GET", f"v1/appCustomProductPageLocalizations/{l['id']}/searchKeywords?limit=200")["data"]]
        return l["attributes"]["locale"], of("appScreenshot"), of("appPreview"), words
    with ThreadPoolExecutor(5) as pool:
        for line in pool.map(one, call("GET", f"v1/appCustomProductPageVersions/{v['id']}/appCustomProductPageLocalizations?limit=50")["data"]):
            print(*line, flush=True)

if __name__ == "__main__":
    {"page": page, "ipad": ipad, "submit": submit, "state": state}[sys.argv[1]](*sys.argv[2:])
