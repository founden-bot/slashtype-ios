"""Daily App Store activity, including corrections: python3 store/numbers.py [days].
Use the latest N dates Apple supplied per report. Missing dates are unknown.
A purchase can be free. Count transactions, never sum Apple's Paying Users,
attribute a particular transaction to a download, or use these estimates as the book.
"""
import collections, csv, gzip, io, os, sys, urllib.parse, urllib.request
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

REQUEST = "389d11b4-e74e-493e-8b1d-8b344f2b6574"
WANTED = ("App Store Discovery and Engagement Standard", "App Downloads Standard", "App Store Purchases Standard", "App Store Installation and Deletion Standard")


def pages(path):
    from asc import call
    while path:
        reply = call("GET", path)
        yield from reply["data"]
        link = reply.get("links", {}).get("next")
        if link:
            parsed = urllib.parse.urlsplit(link)
            if not parsed.path.startswith("/v1/"):
                raise ValueError("Unexpected pagination link")
            path = parsed.path.lstrip("/") + "?" + parsed.query
        else:
            path = None


def rows(instance):
    for part in pages(f"v1/analyticsReportInstances/{instance}/segments"):
        with urllib.request.urlopen(part["attributes"]["url"], timeout=60) as response:
            raw = response.read()
        if raw.startswith(b"\x1f\x8b"):
            raw = gzip.decompress(raw)
        yield from csv.DictReader(io.StringIO(raw.decode("utf-8-sig")), delimiter="\t")


def newest(instances, days, read=rows):
    """Replace the entire date, combining all segments of the same instance.
    Never assume API order or limit report instances before reconciling dates.
    """
    if days < 1:
        raise ValueError("Choose at least one day")
    by_date = {}
    daily = [i for i in instances if i["attributes"]["granularity"] == "DAILY"]
    for instance in sorted(daily, key=lambda i: i["attributes"]["processingDate"], reverse=True):
        processed = instance["attributes"]["processingDate"]
        if len(by_date) >= days and processed < sorted(by_date)[-days]:
            break
        fresh = collections.defaultdict(list)
        for row in read(instance["id"]):
            if row["Date"] not in by_date:
                fresh[row["Date"]].append(row)
        by_date.update(fresh)
    return {d: by_date[d] for d in sorted(by_date)[-days:]}


def measure(row):
    if "Purchases" not in row:
        return row.get("Event") or row.get("Download Type") or row.get("Event Type") or "Other", int(row["Counts"])
    count = int(row["Purchases"])
    sales = row.get("Sales in USD")
    if count < 0:
        kind = "Refunds"
    elif count == 0:
        kind = "Adjustments"
    elif not sales or float(sales) < 0:
        kind = "Price unknown"
    elif float(sales) == 0:
        kind = "Zero-price purchases"
    else:
        kind = "Positive-sales purchases"
    return kind, count


def show(name, dates):
    print(f"\n{name}: {len(dates)} dates reported")
    for day, entries in dates.items():
        events = collections.defaultdict(collections.Counter)
        places = collections.defaultdict(collections.Counter)
        for row in entries:
            event, n = measure(row)
            events[event][row.get("Source Type") or "Unspecified"] += n
            places[event][row.get("Territory") or "Unspecified"] += n
        for event, total in sorted(events.items()):
            print(day, event, sum(total.values()), "|", dict(total), "|", places[event].most_common(10))


if __name__ == "__main__":
    days = int(sys.argv[1]) if sys.argv[1:] else 30
    for report in pages(f"v1/analyticsReportRequests/{REQUEST}/reports?limit=200"):
        name = report["attributes"]["name"]
        if name in WANTED:
            instances = pages(f"v1/analyticsReports/{report['id']}/instances?filter[granularity]=DAILY&limit=200")
            show(name, newest(instances, days))
