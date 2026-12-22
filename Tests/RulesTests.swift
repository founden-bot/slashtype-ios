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

    func testPlaceholders() {
        XCTAssertEqual(Placeholders.fill("Dear {cursor}, hi", clipboard: nil), .init(text: "Dear , hi", cursorBack: 4))
        XCTAssertFalse(Placeholders.fill("On {date}", clipboard: nil).text.contains("{"))
        XCTAssertEqual(Placeholders.fill("{first name}", clipboard: nil).text, "{first name}")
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
    }
}
