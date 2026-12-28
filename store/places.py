"""Where the app stands in the App Store's own search, as an iPhone shows it: python3 store/places.py [country:words ...]
One line per search: our place among the first twelve or so (- when not there), and how many ratings the apps shown have,
in their order: a row of small numbers is a search a new name can still win. The App Store's website answers it. Apple's older
search API ranks differently (26 Dec 2026: 11th there for "kopyala yapıştır" in Turkey, 1st in the App Store itself).
One at a time with a pause: Apple stops answering after about a hundred quick ones."""
import json, re, sys, time, urllib.parse, urllib.request

APP = "6850892977"
SEARCHES = ["kr:복붙키보드", "kr:상용구", "tw:複製貼上鍵盤", "tw:複製貼上", "tr:kopyala yapıştır", "tr:hazır mesaj", "it:copia e incolla", "it:risposte rapide",
    "ru:копировать вставить", "de:textbausteine", "de:auto paste", "jp:定型文キーボード", "jp:定型文", "fr:copier coller", "es:copiar y pegar", "mx:copiar y pegar",
    "br:copiar e colar", "sa:نسخ ولصق", "nl:auto paste", "id:auto paste", "vn:copy paste", "ph:auto paste keyboard", "us:auto paste keyboard", "us:auto paste",
    "us:copy paste keyboard", "us:text expander", "us:text snippets", "us:text replacement", "gb:text expander", "au:text expander", "ca:text expander", "us:canned responses", "gb:auto paste keyboard", "au:auto paste keyboard", "ca:auto paste keyboard"]
BROWSER = {"User-Agent": "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/19.0 Safari/605.1.15"}

def read(url):
    with urllib.request.urlopen(urllib.request.Request(url, headers=BROWSER), timeout=25) as r: return r.read().decode()

def place(country, words):
    """Our place, and the ratings of the apps shown; None when Apple did not answer, which is no "not there"."""
    page = read(f"https://apps.apple.com/{country}/iphone/search?" + urllib.parse.urlencode({"term": words}))
    shown = list(dict.fromkeys(re.findall(r'/app/[^"\\]*?/id(\d+)', page)))
    if not shown: return None
    known = {str(a["trackId"]): a.get("userRatingCount", 0) for a in json.loads(read(f"https://itunes.apple.com/lookup?id={','.join(shown)}&country={country}"))["results"]}
    return shown.index(APP) + 1 if APP in shown else "-", [known.get(i, "?") for i in shown]

if __name__ == "__main__":
    print(time.strftime("%d %b %Y %H:%M UTC", time.gmtime()))
    for search in sys.argv[1:] or SEARCHES:
        country, words = search.split(":", 1)
        try: found = place(country, words)
        except OSError as e: found = None
        print(country, words, "|", *(("place", found[0], "| ratings", found[1]) if found else ("Apple did not answer",)), flush=True)
        time.sleep(1.5)
