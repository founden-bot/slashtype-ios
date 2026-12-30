import XCTest
@testable import Slashtype

final class CopyTests: XCTestCase {
    func testOnlyUnusedKeywordsAreOffered() {
        let local = [
            Snippet(keyword: "/local", name: "Hours", text: "9 to 5\nMonday to Friday", enter: true, folder: "Shop"),
            Snippet(keyword: "/present", name: "Reply", text: "Thank you!", folder: "Work"),
            Snippet(keyword: "/conflict", text: "Personal"),
            Snippet(keyword: "/named", name: "Name", text: "Reply")
        ]
        let remote = [
            Snippet(keyword: "/present", name: "Reply", text: "Thank you!"),
            Snippet(keyword: "/conflict", text: "Team"),
            Snippet(keyword: "/named", text: "Reply")
        ]
        let before = CopyPlan(local: local, remote: remote)
        XCTAssertEqual(before.available, [local[0]])
        XCTAssertEqual(before.state(of: local[1]), .present)
        XCTAssertEqual(before.state(of: local[2]), .conflict)
        XCTAssertEqual(before.state(of: local[3]), .conflict)
        let updated = remote + [Snippet(keyword: "/local", name: "Hours", text: local[0].text)]
        XCTAssertTrue(CopyPlan(local: local, remote: updated).available.isEmpty)
        let shared = SharedLibrary(snippets: local, synced: updated)
        XCTAssertEqual(shared.all, local)
        XCTAssertEqual(shared.all.first?.enter, true)
        XCTAssertEqual(shared.all.first?.folder, "Shop")
        XCTAssertEqual(SharedLibrary(snippets: shared.snippets).all, local)
    }

    @MainActor
    func testCopyRefusalsAndRetry() async {
        let saved = (1...6).map { Snippet(keyword: "/s"+String($0), text: "Text "+String($0)) }
        let picked = Array(saved.prefix(5))
        var local = saved
        local[0].text = "Changed since selection"
        var remote = [Snippet(keyword: "/s2", text: "Added by a teammate")]
        var attempted = [String]()
        let full = await CopyPlan(local: local, remote: remote).transfer(picked) { item in
            attempted.append(item.keyword)
            if item.keyword == "/s3" {
                remote.append(Snippet(keyword: item.keyword, text: "Taken during copy"))
                throw Cloud.Trouble.refused("exists")
            }
            if item.keyword == "/s5" { throw Cloud.Trouble.refused("limit") }
            remote.append(item)
        }
        XCTAssertNotNil(full)
        XCTAssertEqual(attempted, ["/s3", "/s4", "/s5"])
        XCTAssertEqual(remote.map(\.text), ["Added by a teammate", "Taken during copy", "Text 4"])
        attempted.removeAll()
        let retry = await CopyPlan(local: local, remote: remote).transfer(picked) { attempted.append($0.keyword) }
        XCTAssertNil(retry)
        XCTAssertEqual(attempted, ["/s5"])
    }

    @MainActor
    func testFailureStopsWithoutSendingMore() async {
        let items = [Snippet(keyword: "/a", text: "A"), Snippet(keyword: "/b", text: "B")]
        var attempted = [String]()
        let failed = await CopyPlan(local: items, remote: []).transfer(items) {
            attempted.append($0.keyword)
            throw Cloud.Trouble.offline
        }
        XCTAssertNotNil(failed)
        XCTAssertEqual(attempted, ["/a"])
    }
}
