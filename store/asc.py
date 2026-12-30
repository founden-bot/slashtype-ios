#!/usr/bin/env python3
"""Slashtype for iPhone in App Store Connect, through the Founden platform's API door. Every step can be run again.

  asc.py listing            words in every language of listing.json, category, age answers, rights, free app, where it is offered
  asc.py line               the store page's first line for this time of year (seasons.json), or the everyday one: the only text Apple
                            lets change without a review. Run it any day; it sets only what differs
  asc.py purchase           the one in-app purchase: words, price, places
  asc.py price              its price in every country (prices.json), from now on
  asc.py pictures <dir>     the framed pictures of <dir>/<store language>/: iphone-* in the 6.9" slot, ipad-* in the 13" slot
  asc.py iap-picture <png>  what App Review sees beside the purchase
  asc.py promote [on]       the purchase on the store page itself and in search: made hidden, "on" once 1.3 is on sale
  asc.py event <name>... [submit]   event cards in the store (events/<name>.json): made or set as drafts; "submit" sends them to
                            App Review together, which needs a version on sale that has what they promise
  asc.py review             notes for App Review, with the contact of Slashtype's Mac app
  asc.py build <number>     that processed build on the version being prepared
  asc.py submit             the version to App Review, and the purchase when it is new or has new words
  asc.py state              what Apple holds now
  asc.py update <version> <build> <dir>   a new version from start to submission, once the one before is on sale: the version,
                            its words with What's New (whats-new.json), the pictures, the build, App Review. With an empty
                            <dir> it keeps the pictures of the version before, and stops if Apple did not carry them over
"""
import hashlib, json, os, sys, time, urllib.error, urllib.request
from concurrent.futures import ThreadPoolExecutor

BASE = f"{os.environ['FOUNDEN_BACKEND_URL']}/enterprise/companies/{os.environ['FOUNDEN_COMPANY_ID']}/app-store/api/"
APP, MAC_APP, PRODUCT, USD = "6850892977", "6846371021", "co.slashtype.ios.unlimited", 19.99
HERE = os.path.dirname(os.path.abspath(__file__))
WORDS = json.load(open(os.path.join(HERE, "listing.json")))
SEASONS = json.load(open(os.path.join(HERE, "seasons.json")))
def release_text(version_id, name, suffix):
    current = call("GET", f"v1/appStoreVersions/{version_id}")["data"]["attributes"]["versionString"]
    filename = f"{name}-{current}.{suffix}"
    if current in ("1.0", "1.1", "1.2", "1.3"):
        filename = f"{name}.{suffix}"
    with open(os.path.join(HERE, filename), encoding="utf-8") as file:
        return json.load(file) if suffix == "json" else file.read().strip()

# Mainland China asks for an ICP filing number.
CLOSED = {"CHN"}

def call(method, path, body=None, ok=()):
    for turn in range(3):
        req = urllib.request.Request(BASE + path, method=method, data=json.dumps(body).encode() if body is not None else None,
            headers={"Authorization": f"Bearer {os.environ['FOUNDEN_API_TOKEN']}", "Content-Type": "application/json"})
        try:
            with urllib.request.urlopen(req, timeout=50) as r:
                raw = r.read(); return json.loads(raw) if raw else {}
        except urllib.error.HTTPError as e:
            text = e.read().decode()[:900]
            if e.code in ok: return {"error": e.code, "text": text}
            if e.code >= 500 and turn < 2: time.sleep(3); continue
            raise RuntimeError(f"{method} {path} -> {e.code}: {text}")
        except TimeoutError:
            # What only reads or sets can be asked again; a POST may have been carried out.
            if method == "POST" or turn == 2: raise

def rel(kind, id): return {"data": {"type": kind, "id": id}}
def patch(kind, id, attributes=None, relationships=None):
    d = {"type": kind, "id": id}
    if attributes: d["attributes"] = attributes
    if relationships: d["relationships"] = relationships
    return call("PATCH", f"v1/{kind}/{id}", {"data": d})
def make(kind, attributes, relationships, v="v1"): return call("POST", f"{v}/{kind}", {"data": {"type": kind, "attributes": attributes, "relationships": relationships}})["data"]
def version(): return call("GET", f"v1/apps/{APP}/appStoreVersions?filter[platform]=IOS")["data"][0]["id"]
def info(): return next(i["id"] for i in call("GET", f"v1/apps/{APP}/appInfos")["data"] if i["attributes"]["state"] != "READY_FOR_DISTRIBUTION")
def places():
    return [t["id"] for t in call("GET", "v1/territories?limit=200")["data"] if t["id"] not in CLOSED]

def line_for(loc, day=None):
    day = day or time.strftime("%Y-%m-%d", time.gmtime())
    return next((s["words"][loc] for s in SEASONS if loc in s["words"] and any(a <= day[-len(a):] and day[-len(b):] <= b for a, b in s["when"])), WORDS[loc]["promotionalText"])

def line():
    """On the version people see and on the one that follows it, or a new version would bring the old line back."""
    for v in call("GET", f"v1/apps/{APP}/appStoreVersions?filter[platform]=IOS&limit=2")["data"]:
        new = [(l["id"], l["attributes"]["locale"]) for l in call("GET", f"v1/appStoreVersions/{v['id']}/appStoreVersionLocalizations?limit=50")["data"]
               if l["attributes"]["locale"] in WORDS and l["attributes"]["promotionalText"] != line_for(l["attributes"]["locale"])]
        done = []
        for id, loc in new:
            try: patch("appStoreVersionLocalizations", id, {"promotionalText": line_for(loc)}); done.append(loc)
            except RuntimeError as e: print(v["attributes"]["versionString"], loc, "not changed:", str(e)[-300:]); break
        print(v["attributes"]["versionString"], v["attributes"]["appVersionState"], "line set:", ", ".join(done) or "nothing to change", flush=True)

def words():
    v, i = version(), info()
    first = len(call("GET", f"v1/apps/{APP}/appStoreVersions?filter[platform]=IOS")["data"]) == 1  # an app's first version has no news
    news = release_text(v, "whats-new", "json") if not first else {}
    patch("apps", APP, {"contentRightsDeclaration": "DOES_NOT_USE_THIRD_PARTY_CONTENT"})
    patch("appInfos", i, relationships={"primaryCategory": rel("appCategories", "UTILITIES"), "secondaryCategory": rel("appCategories", "PRODUCTIVITY")})
    patch("appStoreVersions", v, {"copyright": "2026 O-mega Enterprise, Inc.", "releaseType": "AFTER_APPROVAL"})
    names = {l["attributes"]["locale"]: l["id"] for l in call("GET", f"v1/appInfos/{i}/appInfoLocalizations?limit=50")["data"]}
    texts = {l["attributes"]["locale"]: l["id"] for l in call("GET", f"v1/appStoreVersions/{v}/appStoreVersionLocalizations?limit=50")["data"]}
    def one(loc):
        w = WORDS[loc]
        a = {"name": w["name"], "subtitle": w["subtitle"], "privacyPolicyUrl": "https://slashtype.co/legal/privacy"}
        b = {**{k: w[k] for k in ("description", "keywords")}, "promotionalText": line_for(loc), "supportUrl": "https://slashtype.co/contact", "marketingUrl": "https://slashtype.co"}
        patch("appInfoLocalizations", names[loc], a) if loc in names else make("appInfoLocalizations", {"locale": loc, **a}, {"appInfo": rel("appInfos", i)})
        if not first: b["whatsNew"] = news[loc]
        # A name in a new language makes that language on the version too.
        held = texts if loc in texts else {l["attributes"]["locale"]: l["id"] for l in call("GET", f"v1/appStoreVersions/{v}/appStoreVersionLocalizations?limit=50")["data"]}
        patch("appStoreVersionLocalizations", held[loc], b) if loc in held else make("appStoreVersionLocalizations", {"locale": loc, **b}, {"appStoreVersion": rel("appStoreVersions", v)})
        print("words", loc, flush=True)
    with ThreadPoolExecutor(4) as pool: list(pool.map(one, WORDS))  # a refusal (a name another app has) stops here, before anything is handed in
    return "words set"

def age():
    a = call("GET", f"v1/appInfos/{info()}/ageRatingDeclaration")["data"]
    levels = {"alcoholTobaccoOrDrugUseOrReferences", "contests", "gamblingSimulated", "matureOrSuggestiveThemes", "medicalOrTreatmentInformation", "profanityOrCrudeHumor",
              "sexualContentGraphicAndNudity", "sexualContentOrNudity", "violenceRealisticProlongedGraphicOrSadistic", "violenceCartoonOrFantasy", "horrorOrFearThemes", "violenceRealistic", "gunsOrOtherWeapons"}
    left = {"kidsAgeBand", "ageRatingOverride", "ageRatingOverrideV2", "koreaAgeRatingOverride", "developerAgeRatingInfoUrl", "gracRatingClassificationNumber"}
    patch("ageRatingDeclarations", a["id"], {k: "NONE" if k in levels else False for k in a["attributes"] if k not in left})
    return "age answers set"

def free():
    pts = call("GET", f"v1/apps/{APP}/appPricePoints?filter[territory]=USA&limit=200")["data"]
    p = next(x for x in pts if float(x["attributes"]["customerPrice"]) == 0)
    call("POST", "v1/appPriceSchedules", {"data": {"type": "appPriceSchedules", "relationships": {"app": rel("apps", APP), "baseTerritory": rel("territories", "USA"),
        "manualPrices": {"data": [{"type": "appPrices", "id": "${free}"}]}}},
        "included": [{"type": "appPrices", "id": "${free}", "attributes": {"startDate": None}, "relationships": {"appPricePoint": rel("appPricePoints", p["id"])}}]})
    return "free to download"

def offered():
    if call("GET", f"v1/apps/{APP}/appAvailabilityV2", ok=(404,)).get("data"): return "already offered"
    where = places(); every = where + sorted(CLOSED)
    call("POST", "v2/appAvailabilities", {"data": {"type": "appAvailabilities", "attributes": {"availableInNewTerritories": True}, "relationships": {
        "app": rel("apps", APP), "territoryAvailabilities": {"data": [{"type": "territoryAvailabilities", "id": f"${{{t}}}"} for t in every]}}},
        "included": [{"type": "territoryAvailabilities", "id": f"${{{t}}}", "attributes": {"available": t not in CLOSED}, "relationships": {"territory": rel("territories", t)}} for t in every]})
    return f"offered in {len(where)} places"

def together(jobs):
    with ThreadPoolExecutor(4) as pool:
        for job in [pool.submit(f) for f in jobs]:
            try: print(job.result(), flush=True)
            except Exception as e: print("FAILED", e, flush=True)

def purchases(): return call("GET", f"v1/apps/{APP}/inAppPurchasesV2?limit=50")["data"]

def purchase():
    have = {p["attributes"]["productId"]: p for p in purchases()}
    p = have.get(PRODUCT) or make("inAppPurchases", {"name": "Unlimited snippets", "productId": PRODUCT, "inAppPurchaseType": "NON_CONSUMABLE", "familySharable": True}, {"app": rel("apps", APP)}, "v2")
    i = p["id"]
    said = {l["attributes"]["locale"]: l["id"] for l in call("GET", f"v2/inAppPurchases/{i}/inAppPurchaseLocalizations?limit=50")["data"]}
    for loc, w in WORDS.items():
        if loc not in said: make("inAppPurchaseLocalizations", {"locale": loc, **w["iap"]}, {"inAppPurchaseV2": rel("inAppPurchases", i)}); print("purchase words", loc)
    if not (call("GET", f"v2/inAppPurchases/{i}/iapPriceSchedule", ok=(404,)).get("data")):
        pts = call("GET", f"v2/inAppPurchases/{i}/pricePoints?filter[territory]=USA&limit=200")
        points = pts["data"]
        while pts.get("links", {}).get("next"):
            pts = call("GET", pts["links"]["next"].split("apple.com/", 1)[1]); points += pts["data"]
        pt = next(x for x in points if float(x["attributes"]["customerPrice"]) == USD)
        print("we get", pt["attributes"].get("proceeds"), "of", USD)
        call("POST", "v1/inAppPurchasePriceSchedules", {"data": {"type": "inAppPurchasePriceSchedules", "relationships": {
            "inAppPurchase": rel("inAppPurchases", i), "baseTerritory": rel("territories", "USA"), "manualPrices": {"data": [{"type": "inAppPurchasePrices", "id": "${p}"}]}}},
            "included": [{"type": "inAppPurchasePrices", "id": "${p}", "attributes": {"startDate": None}, "relationships": {
                "inAppPurchaseV2": rel("inAppPurchases", i), "inAppPurchasePricePoint": rel("inAppPurchasePricePoints", pt["id"])}}]})
    call("POST", "v1/inAppPurchaseAvailabilities", {"data": {"type": "inAppPurchaseAvailabilities", "attributes": {"availableInNewTerritories": True},
        "relationships": {"inAppPurchase": rel("inAppPurchases", i), "availableTerritories": {"data": [{"type": "territories", "id": t} for t in places()]}}}})
    print(PRODUCT, i, call("GET", f"v2/inAppPurchases/{i}")["data"]["attributes"]["state"])

def price(*window):
    """store/prices.json on the purchase, from now on: the US price, and a lower one where people earn less.
    `price <from> <to>` (two days, YYYY-MM-DD) makes it free everywhere from the first day until the second begins; Apple goes
    back to the same prices by itself. Without days, a free time that was planned is taken off again."""
    if window and not (len(window) == 2 and window[0] < window[1]): sys.exit("price <from> <to>: two days, the first one earlier")
    want = json.load(open(os.path.join(HERE, "prices.json")))
    i = purchases()[0]["id"]
    pts = call("GET", f"v2/inAppPurchases/{i}/pricePoints?filter[territory]=USA&limit=200"); points = pts["data"]
    while pts.get("links", {}).get("next"): pts = call("GET", pts["links"]["next"].split("apple.com/", 1)[1]); points += pts["data"]
    cost = lambda p: float(p["attributes"]["customerPrice"])
    base = min(points, key=lambda p: abs(cost(p) - want["usd"]))
    # Prices people know: whole dollars less a cent.
    usual = [p for p in points if round(cost(p) % 1, 2) == 0.99]
    sold = set(places())
    level = {t: min(usual, key=lambda p: abs(cost(p) - want["usd"] * s)) for t, s in want["share"].items() if t in sold}
    def there(p):
        d = call("GET", f"v1/inAppPurchasePricePoints/{p['id']}/equalizations?limit=200&include=territory")
        return p["id"], {x["relationships"]["territory"]["data"]["id"]: x for x in d["data"]}
    with ThreadPoolExecutor(4) as pool: local = dict(pool.map(there, {p["id"]: p for p in level.values()}.values()))
    chosen = {"USA": base["id"], **{t: local[p["id"]][t]["id"] for t, p in level.items() if t in local[p["id"]]}}
    parts = [(t, None, None, p) for t, p in chosen.items()]
    if window:
        zero = next(p for p in points if cost(p) == 0)
        free = {"USA": zero["id"], **{t: x["id"] for t, x in there(zero)[1].items()}}
        parts = [x for t, p in chosen.items() for x in ((t, None, window[0], p), (t, *window, free[t]), (t, window[1], None, p))]
    names = [f"${{{t}{n}}}" for n, (t, *_) in enumerate(parts)]
    call("POST", "v1/inAppPurchasePriceSchedules", {"data": {"type": "inAppPurchasePriceSchedules", "relationships": {
        "inAppPurchase": rel("inAppPurchases", i), "baseTerritory": rel("territories", "USA"),
        "manualPrices": {"data": [{"type": "inAppPurchasePrices", "id": n} for n in names]}}},
        "included": [{"type": "inAppPurchasePrices", "id": n, "attributes": {"startDate": a, "endDate": b}, "relationships": {
            "inAppPurchaseV2": rel("inAppPurchases", i), "inAppPurchasePricePoint": rel("inAppPurchasePricePoints", p)}} for n, (t, a, b, p) in zip(names, parts)]})
    if window: print("free from", window[0], "until", window[1])
    print("US", cost(base), "| of its own in", len(chosen) - 1, "places, such as", {t: local[level[t]["id"]][t]["attributes"]["customerPrice"] for t in ("DEU", "BRA", "IDN", "TUR", "JPN") if t in level})

def upload(kind, body, data):
    made = call("POST", f"v1/{kind}", {"data": {"type": kind, **body}})["data"]
    for op in made["attributes"]["uploadOperations"]:
        urllib.request.urlopen(urllib.request.Request(op["url"], data=data[op["offset"]:op["offset"] + op["length"]], method=op["method"],
                               headers={h["name"]: h["value"] for h in op.get("requestHeaders", [])}), timeout=120).read()
    patch(kind, made["id"], {"uploaded": True, **({} if kind == "appEventScreenshots" else {"sourceFileChecksum": hashlib.md5(data).hexdigest()})})
    return made["id"]

def pictures(folder):
    """One language after another, four at once; a store language without a folder shows the English pictures."""
    together([lambda l=l: one_language(os.path.join(folder, l), l) for l in sorted(os.listdir(folder)) if l in WORDS])

def one_language(folder, loc):
    text = next(l["id"] for l in call("GET", f"v1/appStoreVersions/{version()}/appStoreVersionLocalizations?limit=50")["data"] if l["attributes"]["locale"] == loc)
    sets = {s["attributes"]["screenshotDisplayType"]: s["id"] for s in call("GET", f"v1/appStoreVersionLocalizations/{text}/appScreenshotSets")["data"]}
    for kind, slot in (("iphone", "APP_IPHONE_67"), ("ipad", "APP_IPAD_PRO_3GEN_129")):
        names = sorted(f for f in os.listdir(folder) if f.startswith(kind) and f.endswith((".png", ".jpg")))
        if not names: continue
        s = sets.get(slot) or make("appScreenshotSets", {"screenshotDisplayType": slot}, {"appStoreVersionLocalization": rel("appStoreVersionLocalizations", text)})["id"]
        for old in call("GET", f"v1/appScreenshotSets/{s}/appScreenshots")["data"]: call("DELETE", f"v1/appScreenshots/{old['id']}")
        ids = []
        for name in names:
            data = open(os.path.join(folder, name), "rb").read()
            ids.append(upload("appScreenshots", {"attributes": {"fileName": name, "fileSize": len(data)}, "relationships": {"appScreenshotSet": rel("appScreenshotSets", s)}}, data))
        call("PATCH", f"v1/appScreenshotSets/{s}/relationships/appScreenshots", {"data": [{"type": "appScreenshots", "id": i} for i in ids]})
    return f"pictures {loc}"

def iap_picture(path):
    p = purchases()[0]; data = open(path, "rb").read()
    old = call("GET", f"v2/inAppPurchases/{p['id']}/appStoreReviewScreenshot", ok=(404,)).get("data")
    if old: call("DELETE", f"v1/inAppPurchaseAppStoreReviewScreenshots/{old['id']}")
    upload("inAppPurchaseAppStoreReviewScreenshots", {"attributes": {"fileName": os.path.basename(path), "fileSize": len(data)}, "relationships": {"inAppPurchaseV2": rel("inAppPurchases", p["id"])}}, data)
    print("picture on", p["attributes"]["productId"])

def promote(on=None):
    """The purchase on the app's store page and in search, with its picture (purchase.jpg, 1024 x 1024). Hidden until
    "promote on": only 1.3 and later finish a purchase begun there, so that waits until 1.3 is on sale."""
    p = purchases()[0]["id"]
    if not call("GET", f"v2/inAppPurchases/{p}/images", ok=(404,)).get("data"):
        data = open(os.path.join(HERE, "purchase.jpg"), "rb").read()
        upload("inAppPurchaseImages", {"attributes": {"fileName": "purchase.jpg", "fileSize": len(data)}, "relationships": {"inAppPurchase": rel("inAppPurchases", p)}}, data)
    held = call("GET", f"v1/apps/{APP}/promotedPurchases?limit=20").get("data") or [make("promotedPurchases", {"visibleForAllUsers": False, "enabled": True}, {"app": rel("apps", APP), "inAppPurchaseV2": rel("inAppPurchases", p)})]
    if on: patch("promotedPurchases", held[0]["id"], {"visibleForAllUsers": True, "enabled": True})
    print("promoted purchase", call("GET", f"v1/promotedPurchases/{held[0]['id']}")["data"]["attributes"], "picture", [i["attributes"].get("state") for i in call("GET", f"v2/inAppPurchases/{p}/images")["data"]])

def event(*names):
    ids = [card(n) for n in names if n != "submit"]
    if names[-1] != "submit": return
    sub = make("reviewSubmissions", {"platform": "IOS"}, {"app": rel("apps", APP)})["id"]
    for id in ids: call("POST", "v1/reviewSubmissionItems", {"data": {"type": "reviewSubmissionItems", "relationships": {"reviewSubmission": rel("reviewSubmissions", sub), "appEvent": rel("appEvents", id)}}})
    print("submitted:", patch("reviewSubmissions", sub, {"submitted": True})["data"]["attributes"]["state"])

def card(name):
    """A card in the App Store's search and on the store page for what the app has for a while, its words in the languages of its places.
    One card per language area: a phone in any other language shows the card's primary one. Apple shows five at once."""
    folder = os.path.join(HERE, "events"); e = json.load(open(os.path.join(folder, name + ".json")))
    when = [{"territories": e["places"], "publishStart": e["shown"], "eventStart": e["starts"], "eventEnd": e["ends"]}]
    a = {"badge": e["badge"], "deepLink": e["link"], "purchaseRequirement": "NO_COST_ASSOCIATED", "primaryLocale": e["primary"], "priority": "HIGH", "purpose": e["purpose"], "territorySchedules": when}
    held = next((x["id"] for x in call("GET", f"v1/apps/{APP}/appEvents?limit=50")["data"] if x["attributes"]["referenceName"] == e["reference"]), None)
    if held: patch("appEvents", held, a)
    else: held = make("appEvents", {"referenceName": e["reference"], **a}, {"app": rel("apps", APP)})["id"]
    have = {l["attributes"]["locale"]: l["id"] for l in call("GET", f"v1/appEvents/{held}/localizations?limit=50")["data"]}
    for loc in set(have) - set(e["words"]): call("DELETE", f"v1/appEventLocalizations/{have.pop(loc)}")
    for loc, (title, short, long) in e["words"].items():
        w = {"name": title, "shortDescription": short, "longDescription": long}
        if loc in have: patch("appEventLocalizations", have[loc], w)
        else: have[loc] = make("appEventLocalizations", {"locale": loc, **w}, {"appEvent": rel("appEvents", held)})["id"]
        there = set()
        for x in call("GET", f"v1/appEventLocalizations/{have[loc]}/appEventScreenshots")["data"]:
            if x["attributes"]["assetDeliveryState"]["state"] == "AWAITING_UPLOAD": call("DELETE", f"v1/appEventScreenshots/{x['id']}")  # one that broke off
            else: there.add(x["attributes"]["appEventAssetType"])
        for kind, file in (("EVENT_CARD", e["card"]), ("EVENT_DETAILS_PAGE", e["page"])):
            if kind in there: continue
            data = open(os.path.join(folder, file), "rb").read()
            upload("appEventScreenshots", {"attributes": {"fileName": file, "fileSize": len(data), "appEventAssetType": kind}, "relationships": {"appEventLocalization": rel("appEventLocalizations", have[loc])}}, data)
        print("event", loc, flush=True)
    a = call("GET", f"v1/appEvents/{held}")["data"]["attributes"]; print("event", held, a["referenceName"], a["eventState"], a["territorySchedules"])
    return held

def review():
    v = version()
    mac = call("GET", f"v1/apps/{MAC_APP}/appStoreVersions?limit=1")["data"][0]["id"]
    held = call("GET", f"v1/appStoreVersions/{mac}/appStoreReviewDetail")["data"]["attributes"]
    a = {**{k: held[k] for k in ("contactFirstName", "contactLastName", "contactEmail")}, "contactPhone": "<secret>founder_phone</secret>", "demoAccountRequired": False,
         "notes": release_text(v, "review-notes", "txt")}
    cur = call("GET", f"v1/appStoreVersions/{v}/appStoreReviewDetail", ok=(404,)).get("data")
    patch("appStoreReviewDetails", cur["id"], a) if cur else make("appStoreReviewDetails", a, {"appStoreVersion": rel("appStoreVersions", v)})
    print("review details set")

def build(number):
    b = call("GET", f"v1/builds?filter[app]={APP}&filter[version]={number}")["data"]
    if not b: raise SystemExit(f"build {number} is not in App Store Connect yet")
    print("build", number, b[0]["attributes"].get("processingState"))
    call("PATCH", f"v1/appStoreVersions/{version()}/relationships/build", {"data": {"type": "builds", "id": b[0]["id"]}})

def submit():
    """The version, and the purchase while a version of it waits: Apple wants an app's first purchase with a version."""
    held = call("GET", f"v1/reviewSubmissions?filter[app]={APP}&filter[platform]=IOS")["data"]
    sub = next((r["id"] for r in held if r["attributes"]["state"] == "READY_FOR_REVIEW"), None) or make("reviewSubmissions", {"platform": "IOS"}, {"app": rel("apps", APP)})["id"]
    def add(name, id):
        try: call("POST", "v1/reviewSubmissionItems", {"data": {"type": "reviewSubmissionItems", "relationships": {"reviewSubmission": rel("reviewSubmissions", sub), name: rel(name + "s", id)}}}); print("in the submission:", name, flush=True)
        except RuntimeError as e:
            if "already" not in str(e).lower(): raise
            print("already in it:", name, flush=True)
    add("appStoreVersion", version())
    for p in purchases():  # on sale and "APPROVED" while words added since wait in a newer version of it, which goes in too
        newest = max(call("GET", f"v2/inAppPurchases/{p['id']}/versions")["data"], key=lambda v: v["attributes"]["version"])
        if newest["attributes"]["state"] != "APPROVED": add("inAppPurchaseVersion", newest["id"])
    for turn in range(4):
        try: print("submitted:", patch("reviewSubmissions", sub, {"submitted": True})["data"]["attributes"]["state"]); return
        except RuntimeError as e:
            if "try again later" not in str(e) or turn == 3: raise
            time.sleep(12)  # Apple is still preparing the version

def carried():
    """Whether the newest version has every picture of the one before it."""
    def held(v):
        def sets(l): return [((l["attributes"]["locale"], s["attributes"]["screenshotDisplayType"]), len(s["relationships"]["appScreenshots"]["data"]))
                             for s in call("GET", f"v1/appStoreVersionLocalizations/{l['id']}/appScreenshotSets?include=appScreenshots&limit[appScreenshots]=10")["data"]]
        with ThreadPoolExecutor(6) as pool:
            return dict(x for found in pool.map(sets, call("GET", f"v1/appStoreVersions/{v}/appStoreVersionLocalizations?limit=50")["data"]) for x in found)
    new, old = (held(v["id"]) for v in call("GET", f"v1/apps/{APP}/appStoreVersions?filter[platform]=IOS&limit=2")["data"])
    missing = [k for k, n in old.items() if new.get(k, 0) < n]
    print("pictures:", sum(new.values()), "of", sum(old.values()), flush=True)
    if missing: raise SystemExit(f"pictures of the version before are missing: {missing}")

def update(name, number, folder):
    held = call("GET", f"v1/apps/{APP}/appStoreVersions?filter[platform]=IOS")["data"]
    if held[0]["attributes"]["versionString"] != name:
        if held[0]["attributes"]["appVersionState"] != "READY_FOR_DISTRIBUTION": raise SystemExit(f"{held[0]['attributes']['versionString']} is {held[0]['attributes']['appVersionState']}: wait until it is on sale")
        make("appStoreVersions", {"platform": "IOS", "versionString": name, "releaseType": "AFTER_APPROVAL"}, {"app": rel("apps", APP)})
    print(words()); purchase(); promote(); pictures(folder); os.listdir(folder) or carried(); review(); build(number); submit()

def state():
    for x in call("GET", f"v1/apps/{APP}/appStoreVersions?include=build")["data"]:
        print("version", x["attributes"]["versionString"], x["attributes"]["appVersionState"], "build", (x["relationships"].get("build", {}).get("data") or {}).get("id"))
    for p in purchases(): print("purchase", p["attributes"]["productId"], p["attributes"]["state"], [f"{v['attributes']['version']} {v['attributes']['state']}" for v in call("GET", f"v2/inAppPurchases/{p['id']}/versions")["data"]])
    for b in call("GET", f"v1/builds?filter[app]={APP}&limit=5")["data"]: print("build", b["attributes"]["version"], b["attributes"]["processingState"])
    for r in call("GET", f"v1/reviewSubmissions?filter[app]={APP}&filter[platform]=IOS")["data"]:
        items = call("GET", f"v1/reviewSubmissions/{r['id']}/items?limit=50")["data"]
        print("submission", r["id"], r["attributes"]["state"], r["attributes"].get("submittedDate"), [i["attributes"]["state"] for i in items])

if __name__ == "__main__":
    step, rest = sys.argv[1], sys.argv[2:]
    {"listing": lambda: together((words, age, free, offered)), "line": line, "purchase": purchase, "price": price, "pictures": pictures, "iap-picture": iap_picture, "promote": promote, "event": event, "review": review, "build": build, "submit": submit, "update": update, "state": state}[step](*rest)
