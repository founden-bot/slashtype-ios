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
        XCTAssertEqual(shop.unlimited?.displayPrice, "$9.99")
        let before = await shop.readOwned()
        XCTAssertFalse(before)
        while library.canAdd { library.put(Snippet(keyword: "/t\(library.snippets.count)", text: "x")) }
        XCTAssertEqual(library.snippets.count, SharedLibrary.freeLimit)
        let bought = try await session.buyProduct(identifier: Shop.product)
        let owned = await shop.readOwned()
        XCTAssertTrue(owned && library.canAdd, "bought: no limit")
        XCTAssertEqual(SharedLibrary.load()?.unlimited, true, "the keyboard's file says so too")
        try session.refundTransaction(identifier: UInt(bought.id))
        var after = true
        for _ in 0 ..< 20 where after { try await Task.sleep(for: .milliseconds(500)); after = await shop.readOwned() }
        XCTAssertFalse(after || library.canAdd, "refunded: the limit is back")
        XCTAssertEqual(library.snippets.count, SharedLibrary.freeLimit, "and every snippet is still there")
        for s in library.snippets where s.keyword.hasPrefix("/t") && s.text == "x" { library.delete(s) }
    }
}
