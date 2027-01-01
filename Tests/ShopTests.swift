import StoreKit
import StoreKitTest
import XCTest
@testable import Slashtype

/// The one purchase, in Apple's test shop: bought, it lifts the limit; refunded, the limit is back and nothing is lost.
@MainActor
final class ShopTests: XCTestCase {
    func testBoughtAndRefunded() async throws {
        let session = try SKTestSession(contentsOf: XCTUnwrap(Bundle(for: Self.self).url(forResource: "Slashtype", withExtension: "storekit")))
        session.resetToDefaultState()
        session.clearTransactions()
        session.disableDialogs = true
        let library = Library(), shop = Shop(library: library)
        await shop.load()
        XCTAssertEqual(shop.unlimited?.displayPrice, "$19.99")
        let before = await shop.readOwned()
        XCTAssertFalse(before)
        while library.canAdd { library.put(Snippet(keyword: "/t\(library.snippets.count)", text: "x")) }
        XCTAssertEqual(library.snippets.count, SharedLibrary.freeLimit)
        let reply = Snippet(keyword: "/collect", text: "Your order is ready.", enter: true)
        let received = try ReplyFile.decode(ReplyFile([reply]).bytes)
        XCTAssertThrowsError(try library.importReplies(received))
        XCTAssertEqual(library.snippets.count, SharedLibrary.freeLimit)
        let bought = try await session.buyProduct(identifier: Shop.product)
        var owned = false
        for _ in 0 ..< 20 where !owned { try await Task.sleep(for: .milliseconds(500)); owned = await shop.readOwned() }
        var said: [String] = []
        if !owned {
            for await r in StoreKit.Transaction.currentEntitlements {
                if case .unverified(let t, let e) = r { said.append("unverified \(t.productID) \(e)") } else { said.append("verified \(r.unsafePayloadValue.productID)") }
            }
        }
        XCTAssertTrue(owned && library.canAdd, "bought: no limit; Apple lists \(said)")
        XCTAssertEqual(SharedLibrary.load()?.unlimited, true, "the keyboard's file says so too")
        try library.importReplies(received)
        XCTAssertEqual(SharedLibrary.load()?.snippets.first?.text, reply.text)
        XCTAssertNil(SharedLibrary.load()?.snippets.first?.enter)
        XCTAssertEqual(library.snippets.count, SharedLibrary.freeLimit + 1)
        try session.refundTransaction(identifier: UInt(bought.id))
        var after = true
        for _ in 0 ..< 20 where after { try await Task.sleep(for: .milliseconds(500)); after = await shop.readOwned() }
        XCTAssertFalse(after || library.canAdd, "refunded: the limit is back")
        XCTAssertEqual(library.snippets.count, SharedLibrary.freeLimit + 1, "and every snippet is still there")
        XCTAssertThrowsError(try library.importReplies([Snippet(keyword: "/later", text: "Another reply")]))
        library.delete(try XCTUnwrap(library.snippets.first { $0.keyword == reply.keyword }))
        for s in library.snippets where s.keyword.hasPrefix("/t") && s.text == "x" { library.delete(s) }
    }
}
