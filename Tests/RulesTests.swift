import XCTest
@testable import Slashtype

final class RulesTests: XCTestCase {
    let keys: Set<String> = ["/addr", "/mo", "/monitor", "/sig", "omw"]

    func type(_ text: String, into start: String = "") -> String {
        var field = start
        for c in text {
            if let m = KeywordRule.match(typing: c, after: field, keywords: keys) {
                field.removeLast(m.erase)
                field += "<\(m.keyword)>" + (m.replay ? String(c) : "")
            } else { field.append(c) }
        }
        return field
    }

    func testExpandsOnTheLastCharacter() {
        XCTAssertEqual(type("/addr"), "</addr>")
        XCTAssertEqual(type("Send it to /addr please"), "Send it to </addr> please")
        XCTAssertEqual(type("(/sig"), "(</sig>")
        XCTAssertEqual(type("line\n/sig"), "line\n</sig>")
    }

    func testNeverInsideAWordOrAPath() {
        XCTAssertEqual(type("src/addr"), "src/addr")
        XCTAssertEqual(type("http://x.com/sig"), "http://x.com/sig")
        XCTAssertEqual(type("tomw"), "tomw")
    }

    func testAfterALetterWhereWordsHaveNoSpaces() {
        XCTAssertEqual(type("请寄到/addr"), "请寄到</addr>")
        XCTAssertEqual(type("ส่งมาที่/addr"), "ส่งมาที่</addr>")
        XCTAssertEqual(type("住所は/sigです"), "住所は</sig>です")
        XCTAssertEqual(type("адрес/addr"), "адрес/addr")
        XCTAssertEqual(KeywordRule.word(endingIn: "请寄到/ad"), "/ad")
        XCTAssertEqual(KeywordRule.word(endingIn: "src/ad"), "src/ad")
    }

    func testAKeywordThatStartsALongerOneWaits() {
        XCTAssertEqual(type("/mo"), "/mo")
        XCTAssertEqual(type("/mo "), "</mo> ")
        XCTAssertEqual(type("/mo."), "</mo>.")
        XCTAssertEqual(type("/monitor"), "</monitor>")
        XCTAssertEqual(type("/moon "), "/moon ")
    }

    func testOffers() {
        let list = [Snippet(keyword: "/addr", name: "Home address", text: "a"), Snippet(keyword: "/late", name: "", text: "b")]
        XCTAssertEqual(KeywordRule.offers(for: "/", in: list).count, 2)
        XCTAssertEqual(KeywordRule.offers(for: "/a", in: list).map(\.keyword), ["/addr"])
        XCTAssertEqual(KeywordRule.offers(for: "ho", in: list).map(\.keyword), ["/addr"])
        XCTAssertEqual(KeywordRule.offers(for: "LA", in: list).map(\.keyword), ["/late"])
        XCTAssertEqual(KeywordRule.offers(for: "h", in: list), [])
        XCTAssertEqual(KeywordRule.word(endingIn: "Call me at /ad"), "/ad")
        XCTAssertEqual(KeywordRule.word(endingIn: "Call "), "")
    }

    /// A library an older version wrote has no "enter"; it is read as it is, and the choice survives being saved.
    func testFolders() {
        var lib = SharedLibrary(snippets: [Snippet(keyword: "/b", text: "1", folder: "Work"), Snippet(keyword: "/a", text: "2")], synced: [Snippet(keyword: "/c", text: "3", folder: "home")])
        XCTAssertEqual(lib.folders, ["home", "Work"], "in the order of the alphabet, whatever the capitals")
        XCTAssertTrue(lib.snippets[0].matches("wor"), "a search finds a folder's snippets")
        lib.move(folder: "home", to: "Work")
        XCTAssertEqual(lib.folders, ["Work"])
        lib.move(folder: "Work", to: nil)
        XCTAssertEqual(lib.folders, [], "a folder is gone with its last snippet, and the snippets stay")
        XCTAssertEqual(lib.all.count, 3)
        XCTAssertEqual(Folders.name("  work ", among: ["Work"]), "Work", "one folder, however it is typed")
        XCTAssertNil(Folders.name("  ", among: []))
    }

    func testReturnAfterASnippet() throws {
        let old = Data(#"{"snippets":[{"id":"6F9619FF-8B86-D011-B42D-00C04FC964FF","keyword":"/a","name":"A","text":"b"}],"synced":[],"unlimited":true}"#.utf8)
        var library = try JSONDecoder().decode(SharedLibrary.self, from: old)
        XCTAssertNil(library.snippets[0].enter)
        XCTAssertTrue(library.unlimited)
        library.snippets[0].enter = true
        XCTAssertEqual(try JSONDecoder().decode(SharedLibrary.self, from: JSONEncoder().encode(library)).snippets[0].enter, true)
    }

    func testPlaceholders() {
        XCTAssertEqual(Placeholders.fill("Dear {cursor}, hi", clipboard: nil), .init(text: "Dear , hi", cursorBack: 4))
        XCTAssertFalse(Placeholders.fill("On {date}", clipboard: nil).text.contains("{"))
        XCTAssertEqual(Placeholders.fill("{first name}", clipboard: nil).text, "{first name}")
    }

    /// Every keyword Slashtype suggests can be typed on the letters it shows that person first.
    func testSuggestedKeywordsCanBeTyped() {
        for language in ["en", "de", "tr", "ja", "th", "ru", "uk", "el", "he", "ar"] {
            let letters = Alphabet.of(first: language, shown: language)
            for keyword in ["/addr", "/late", "/thanks", "/today", "/email", "/phone", "/pay", "/meet", "/sig", "/reply"] {
                XCTAssertTrue(letters[0].types(Keywords.own(keyword, in: language)), "\(language) \(keyword)")
            }
        }
        XCTAssertEqual(Alphabet.of(first: "ru-RU", shown: "ru").map(\.sign), ["АБВ", "ABC"])
        XCTAssertEqual(Alphabet.of(first: "bg-BG", shown: "ru").map(\.sign), ["АБВ", "ABC"])
        XCTAssertEqual(Alphabet.of(first: "ja-JP", shown: "ja").map(\.sign), ["ABC"])
        XCTAssertEqual(Alphabet.of("tr").upper("i"), "İ")
    }

    func testAKeywordMadeFromAName() {
        func made(_ language: String, _ name: String) -> String { Keywords.from(name, alphabets: Alphabet.of(first: language, shown: language)) }
        XCTAssertEqual(made("en", "Gate code 4821"), "/gate")
        XCTAssertEqual(made("en", "Émile Zola"), "/emile")
        XCTAssertEqual(made("pl", "Łódź"), "/lodz")
        XCTAssertEqual(made("vi", "Địa chỉ nhà"), "/dia")
        XCTAssertEqual(made("ru", "Домашний адрес"), "/домашний")
        XCTAssertEqual(made("el", "Διεύθυνση σπιτιού"), "/διευθυνση")
        XCTAssertEqual(made("ja", "自宅の住所"), "/jitaku")
        XCTAssertEqual(made("ko", "집 주소"), "/jib")
        XCTAssertEqual(made("en", "😀"), "/text")
    }

    func testTheSharedFile() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        XCTAssertNil(SharedLibrary.load(from: url))
        let lib = SharedLibrary(snippets: [Snippet(keyword: "/a", text: "1\n2")], synced: [Snippet(keyword: "/a", text: "x"), Snippet(keyword: "/b", text: "y")], unlimited: true)
        try lib.save(to: url)
        let read = try XCTUnwrap(SharedLibrary.load(from: url))
        XCTAssertEqual(read, lib)
        XCTAssertEqual(read.all.map(\.text), ["1\n2", "y"])
        XCTAssertEqual(read.snippets[0].preview, "1 2")
        XCTAssertEqual(Snippet(keyword: "/late", text: "").title, "Late")
        XCTAssertEqual(Snippet(keyword: "/fit", text: "Chest: {cursor}\nLength: \nSleeve: ").preview, "Chest: Length: Sleeve:")
    }

    /// The replies for people who sell: complete in each language, every keyword one a person can type and use.
    func testReadyAnswers() {
        XCTAssertEqual(Set(ReadyAnswers.all.keys), ["en", "de", "fr", "nl", "it", "es"])
        for (language, ready) in ReadyAnswers.all {
            XCTAssertEqual(ready.answers.count, 8, language)
            XCTAssertEqual(Set(ready.answers.map(\.keyword)).count, 8, language)
            XCTAssertLessThanOrEqual(ready.folder.count, 24, language)
            for a in ready.answers {
                XCTAssertNotNil(a.keyword.range(of: "^/[a-z]{2,12}$", options: .regularExpression), "\(language) \(a.keyword)")
                XCTAssertFalse(a.name.isEmpty || a.text.isEmpty, "\(language) \(a.keyword)")
                XCTAssertFalse(["/late", "/thanks", "/today"].contains(a.keyword), "\(language) \(a.keyword) is a new library's own")
            }
        }
    }

    /// The wishes: six in each language, every keyword one its keyboard can type and none that starts another.
    func testOccasions() throws {
        XCTAssertEqual(Occasion.all.map(\.id), ["lunar", "ramadan", "eid", "fitr", "newyear"])
        XCTAssertEqual(Occasion.all.last?.words.count, 28)
        for o in Occasion.all {
            for (language, ready) in o.words {
                let keywords = ready.answers.map(\.keyword), alphabets = Alphabet.of(first: language, shown: language)
                XCTAssertEqual(Set(keywords).count, 6, "\(o.id) \(language)")
                XCTAssertLessThanOrEqual(ready.folder.count, 24, "\(o.id) \(language)")
                for a in ready.answers {
                    XCTAssertFalse(a.name.isEmpty || a.text.isEmpty, "\(language) \(a.keyword)")
                    XCTAssertTrue(alphabets.contains { $0.types(a.keyword) }, "\(language) \(a.keyword) cannot be typed")
                    XCTAssertFalse(keywords.contains { $0 != a.keyword && $0.hasPrefix(a.keyword) }, "\(language) \(a.keyword) starts another")
                    XCTAssertFalse(["/late", "/thanks", "/today"].contains { Keywords.own($0, in: language) == a.keyword }, "\(language) \(a.keyword) is a new library's own")
                }
            }
        }
    }

    func testWhenAnOccasionIsOffered() {
        func offer(_ day: String, _ language: String) -> String? { (try? Date(day + "T12:00:00Z", strategy: .iso8601)).flatMap { Occasion.on($0, in: language)?.key } }
        XCTAssertNil(offer("2026-12-17", "en"))
        XCTAssertEqual(offer("2026-12-28", "en"), "wishes-newyear-2027")
        XCTAssertEqual(offer("2027-01-14", "ko"), "wishes-newyear-2027", "one New Year, asked once")
        XCTAssertNil(offer("2027-01-15", "ko"))
        XCTAssertEqual(offer("2027-02-06", "ko"), "wishes-lunar-2027")
        XCTAssertNil(offer("2027-02-06", "en"))
        for l in ["ar", "tr", "id"] { XCTAssertEqual(offer("2027-02-08", l), "wishes-ramadan-2027", l) }
        XCTAssertNil(offer("2027-02-08", "en"))
        XCTAssertEqual(offer("2027-03-10", "tr"), "wishes-eid-2027")
        XCTAssertEqual(offer("2027-03-10", "id"), "wishes-fitr-2027")
        XCTAssertEqual(offer("2027-12-20", "de"), "wishes-newyear-2028", "and again the year after")
        XCTAssertNil(offer("2026-12-28", "he"), "no words, no offer")
    }
}
