"""Where the app stands in the App Store's search for the words its page is written for: python3 store/places.py
One line per search: our place in the first 50 (- when not there), and how many ratings the app at place 10 has."""
import json, time, urllib.parse, urllib.request, concurrent.futures as cf

SEARCHES = [("us", "auto paste keyboard"), ("us", "copy paste keyboard"), ("us", "paste keyboard"), ("us", "canned responses"), ("us", "text expander"),
    ("us", "quick reply keyboard"), ("us", "text shortcuts"), ("gb", "auto paste keyboard"), ("de", "auto paste keyboard"), ("de", "textbausteine"),
    ("fr", "copier coller clavier"), ("es", "teclado de pegar"), ("es", "copiar y pegar"), ("mx", "copiar y pegar"), ("br", "copiar e colar"),
    ("it", "copia e incolla"), ("jp", "定型文キーボード"), ("jp", "コピペ"), ("kr", "복붙키보드"), ("kr", "상용구"), ("ru", "копировать вставить клавиатура"),
    ("tr", "kopyala yapıştır"), ("sa", "كيبورد نسخ لصق"), ("tw", "複製貼上鍵盤"), ("vn", "copy paste"), ("id", "auto paste keyboard")]

def place(search):
    country, words = search
    url = "https://itunes.apple.com/search?" + urllib.parse.urlencode({"term": words, "country": country, "entity": "software", "limit": 50})
    for turn in range(3):
        try:
            found = json.load(urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": "iTunes/12"}), timeout=25))["results"]
            ours = next((i + 1 for i, r in enumerate(found) if r["bundleId"] == "co.slashtype.ios"), "-")
            return ours, found[9].get("userRatingCount") if len(found) > 9 else None
        except OSError: time.sleep(4)
    return "?", None

if __name__ == "__main__":
    print(time.strftime("%d %b %Y %H:%M UTC", time.gmtime()))
    with cf.ThreadPoolExecutor(4) as pool:
        for (country, words), (ours, tenth) in zip(SEARCHES, pool.map(place, SEARCHES)): print(country, words, "|", ours, "| place 10 has", tenth, "ratings")
