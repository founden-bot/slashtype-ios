"""Who saw the app in the App Store, who opened its page and who took it, from Apple's own daily reports: python3 store/numbers.py [days]
Per country and per place it was shown in (search, browse, a link). Apple makes a report two days after the day, and only for days with
enough people, so a missing one is not a zero. The reports were switched on 24 Dec 2026 (the request below)."""
import collections, gzip, os, sys, urllib.request
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from asc import call

REQUEST = "389d11b4-e74e-493e-8b1d-8b344f2b6574"
WANTED = ("App Store Discovery and Engagement Standard", "App Downloads Standard", "App Store Purchases Standard", "App Store Installation and Deletion Standard")

def rows(instance):
    for part in call("GET", f"v1/analyticsReportInstances/{instance}/segments")["data"]:
        head, *lines = gzip.decompress(urllib.request.urlopen(part["attributes"]["url"], timeout=40).read()).decode().splitlines()
        yield from (dict(zip(head.split("\t"), l.split("\t"))) for l in lines)

if __name__ == "__main__":
    days = int(sys.argv[1]) if sys.argv[1:] else 30
    for r in call("GET", f"v1/analyticsReportRequests/{REQUEST}/reports?limit=200")["data"]:
        if r["attributes"]["name"] not in WANTED: continue
        made = [i for i in call("GET", f"v1/analyticsReports/{r['id']}/instances?limit=100")["data"] if i["attributes"]["granularity"] == "DAILY"][:days]
        sums = {k: collections.Counter() for k in ("what", "Territory", "Source Type", "Date")}
        for i in made:
            for row in rows(i["id"]):
                n = int(float(row.get("Counts") or row.get("Purchases") or 0)); what = row.get("Event") or row.get("Download Type") or row.get("Content Name") or "?"
                sums["what"][what] += n
                for k in ("Territory", "Source Type", "Date"): sums[k][f"{what}: {row.get(k)}"] += n
        print(f"\n{r['attributes']['name']}: {len(made)} daily reports")
        for k, c in sums.items():
            if c: print(f"  {k}:", ", ".join(f"{a} {b}" for a, b in c.most_common(40)))
