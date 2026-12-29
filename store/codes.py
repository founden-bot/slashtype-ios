#!/usr/bin/env python3
"""Free codes for the full version, given away at places that hand out developers' codes. One offer per place, so Apple counts each
place by itself, and a person can take one code per offer. Codes are secrets: they go into a file outside this repository.

  codes.py new <offer name> <expires YYYY-MM-DD> <count>...   the offer (free, everywhere the app is sold) and its batches of 500 to 25,000
  codes.py shared <offer name> <expires YYYY-MM-DD> <count> <CODE>...   the same offer with codes in words, each good for <count> people:
                                                              one link for all readers of a site
  codes.py save <offer name> <file>                           every single-use code of the offer, one per line
  codes.py state                                              each offer with its batches

A code opens https://apps.apple.com/redeem?ctx=offercodes&id=6850892977&code=<code>, which installs the app too. Apple keeps a
code valid for six months at most and lets an app have 10 offers at a time. The Mac app's purchase for life (ITEM=6846371353, app
6846371021) takes codes from its version 1.1.3, on macOS 15 or later: in its Settings, Redeem Code, or through the same link.
"""
import base64, json, os, sys, urllib.request
from concurrent.futures import ThreadPoolExecutor
from asc import BASE, call, make, places, rel

ITEM = os.environ.get("ITEM", "6850896961")  # another purchase of ours: ITEM=<its id>
FREE = "10000"  # Apple's price point 0.00, the same number in every country

def point(place): return base64.urlsafe_b64encode(json.dumps({"s": ITEM, "t": place, "p": FREE}, separators=(",", ":")).encode()).decode().rstrip("=")
def shown():
    """The platform's door takes only price points it has shown for this app: the free one of the US, then the same of every country."""
    call("GET", f"v2/inAppPurchases/{ITEM}/pricePoints?filter[territory]=USA&limit=5")
    return {p["id"] for p in call("GET", f"v1/inAppPurchasePricePoints/{point('USA')}/equalizations?limit=200")["data"]} | {point("USA")}
def offers(): return call("GET", f"v2/inAppPurchases/{ITEM}/offerCodes?limit=50")["data"]
def offer(name): return next((o for o in offers() if o["attributes"]["name"] == name), None)
def batches(id): return call("GET", f"v1/inAppPurchaseOfferCodes/{id}/oneTimeUseCodes?limit=50")["data"]

def made(name):
    """The offer of that name, made free in every country where the app is sold if Apple has none yet."""
    o = offer(name)
    if not o:
        where, there = places(), shown()
        missing = [p for p in where if point(p) not in there]
        if missing: sys.exit(f"Apple names no free price for {missing}")
        o = call("POST", "v1/inAppPurchaseOfferCodes", {"data": {"type": "inAppPurchaseOfferCodes",
            "attributes": {"name": name, "customerEligibilities": ["NON_SPENDER", "ACTIVE_SPENDER", "CHURNED_SPENDER"]},
            "relationships": {"inAppPurchase": rel("inAppPurchases", ITEM), "prices": {"data": [{"type": "inAppPurchaseOfferPrices", "id": f"${{{p}}}"} for p in where]}}},
            "included": [{"type": "inAppPurchaseOfferPrices", "id": f"${{{p}}}", "relationships": {"territory": rel("territories", p), "pricePoint": rel("inAppPurchasePricePoints", point(p))}} for p in where]})["data"]
    return o

def new(name, expires, *counts):
    o = made(name)
    if not batches(o["id"]):
        for n in counts: make("inAppPurchaseOfferCodeOneTimeUseCodes", {"numberOfCodes": int(n), "expirationDate": expires}, {"offerCode": rel("inAppPurchaseOfferCodes", o["id"])})
    print(name, o["id"], [b["attributes"] for b in batches(o["id"])])

def words(id): return call("GET", f"v1/inAppPurchaseOfferCodes/{id}/customCodes?limit=50")["data"]

def shared(name, expires, count, *codes):
    o = made(name)
    there = {w["attributes"]["customCode"] for w in words(o["id"])}
    for c in codes:
        if c not in there: make("inAppPurchaseOfferCodeCustomCodes", {"customCode": c, "numberOfCodes": int(count), "expirationDate": expires}, {"offerCode": rel("inAppPurchaseOfferCodes", o["id"])})
    print(name, o["id"], len(words(o["id"])), "codes in words, each for", count, "people until", expires)

def save(name, file):
    codes = []
    for b in batches(offer(name)["id"]):
        r = urllib.request.Request(f"{BASE}v1/inAppPurchaseOfferCodeOneTimeUseCodes/{b['id']}/values", headers={"Authorization": f"Bearer {os.environ['FOUNDEN_API_TOKEN']}", "Accept": "text/csv"})
        codes += [c.strip().split(",")[0].strip('"') for c in urllib.request.urlopen(r, timeout=55).read().decode().splitlines()]
    codes = [c for c in codes if c.isalnum() and c.isupper() and len(c) > 8]
    with open(os.open(file, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600), "w") as f: f.write("\n".join(codes) + "\n")
    print(name, len(codes), "codes,", len(set(codes)), "different, in", file)

def state():
    def one(o): return o["attributes"], [(b["attributes"]["numberOfCodes"], b["attributes"]["expirationDate"], b["attributes"]["active"]) for b in batches(o["id"])], call("GET", f"v1/inAppPurchaseOfferCodes/{o['id']}/prices?limit=1")["meta"]["paging"]["total"]
    with ThreadPoolExecutor(4) as ex:
        for a, b, n in ex.map(one, offers()): print(a["name"], "| active" if a["active"] else "| off", "| codes", a["productionCodeCount"], "| batches", b, "| countries", n)

if __name__ == "__main__":
    step, *rest = sys.argv[1:] or ["state"]
    {"new": new, "shared": shared, "save": save, "state": state}[step](*rest)
