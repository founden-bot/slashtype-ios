import XCTest
@testable import Slashtype

final class ReplyFileTests: XCTestCase {
    let source = Snippet(keyword: "/pick", name: "Pickup", text: "Hello [name]!\nCollect at [time]. 🗓", enter: true, folder: "Private")
    let other = Snippet(keyword: "/return", text: "Bring the receipt.")

    func testOnlyReviewedFieldsCrossTheBoundary() throws {
        let data = try ReplyFile([source]).bytes
        let object = try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(Set(object.keys), ["format", "version", "snippets"])
        let rows = try XCTUnwrap(object["snippets"] as? [[String: String]])
        XCTAssertEqual(rows, [["name": source.name, "keyword": source.keyword, "text": source.text]])
        let items = try ReplyFile.decode(data)
        XCTAssertEqual(items.count, 1)
        XCTAssertNil(items[0].enter)
        XCTAssertNil(items[0].folder)
        XCTAssertNotEqual(items[0].id, source.id)
        let web = try JSONSerialization.data(withJSONObject: rows)
        XCTAssertEqual(try ReplyFile.decode(web).first?.text, source.text)
    }

    func testRejectsBadFilesAndIgnoresUntrustedFields() throws {
        let hostile = #"[{"name":"Sample","text":"Hi","keyword":"/a","enter":true,"folder":"Other","unlimited":true}]"#
        let read = try ReplyFile.decode(Data(hostile.utf8))
        XCTAssertNil(read.first?.enter)
        XCTAssertNil(read.first?.folder)
        XCTAssertFalse(try ReplyFile.adding(read, to: SharedLibrary()).unlimited)
        for text in ["", "[]", "{}", "bad", "{\"snippets\":" + hostile + "}", "{\"format\":\"co.slashtype.replies\",\"version\":2,\"snippets\":" + hostile + "}"] {
            XCTAssertThrowsError(try ReplyFile.decode(Data(text.utf8)))
        }
        XCTAssertThrowsError(try ReplyFile.decode(Data(count: ReplyFile.byteLimit + 1)))
        XCTAssertThrowsError(try ReplyFile([source, source]))
        XCTAssertThrowsError(try ReplyFile([Snippet(keyword: "/a", text: " \n")]))
        XCTAssertThrowsError(try ReplyFile([Snippet(keyword: "/a", name: String(repeating: "a", count: 201), text: "hi")]))
        for bad in ["a", "a b", "/\u{202e}a", "/a\u{0}b", String(repeating: "a", count: 65)] {
            XCTAssertThrowsError(try ReplyFile([Snippet(keyword: bad, text: "hi")]))
        }
    }

    func testLimitSelectionAndConflictsAreAtomic() throws {
        var existing = SharedLibrary(snippets: (1..<SharedLibrary.freeLimit).map { Snippet(keyword: "/\($0)", text: "Kept") })
        XCTAssertThrowsError(try ReplyFile.adding([source, other], to: existing))
        let filled = try ReplyFile.adding([source], to: existing)
        XCTAssertEqual(filled.snippets.count, SharedLibrary.freeLimit)
        XCTAssertEqual(filled.snippets.first?.text, source.text)
        XCTAssertNil(filled.snippets.first?.enter)
        XCTAssertThrowsError(try ReplyFile.adding([other], to: filled))
        existing.unlimited = true
        let paid = try ReplyFile.adding([source, other], to: existing)
        XCTAssertEqual(paid.snippets.count, SharedLibrary.freeLimit + 1)
        XCTAssertThrowsError(try ReplyFile.adding([source], to: paid))
        existing.synced = [Snippet(keyword: other.keyword, text: "Team")]
        XCTAssertThrowsError(try ReplyFile.adding([source, other], to: existing))
        XCTAssertEqual(try ReplyFile.adding([source], to: existing).synced, existing.synced)
    }

    func testOpenDocument() async throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".slashtype")
        defer { try? FileManager.default.removeItem(at: file) }
        try ReplyFile([source, other]).bytes.write(to: file)
        let rows = try await ReplyFile.read(file)
        XCTAssertEqual(rows.map(\.text), [source.text, other.text])
        try Data(count: ReplyFile.byteLimit + 1).write(to: file)
        do { _ = try await ReplyFile.read(file); XCTFail() } catch ReplyFile.Problem.tooLarge {}
    }
}
