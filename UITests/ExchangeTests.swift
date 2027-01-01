import XCTest

final class ExchangeTests: XCTestCase {
    let app = XCUIApplication()
    override func setUp() { continueAfterFailure = false }
    func shot(_ name: String) {
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        a.name = name
        a.lifetime = .keepAlways
        add(a)
    }
    func tag(_ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }

    func testSend() throws {
        let pickup = ["keyword": "/pickup", "name": "Pickup", "text": "Your order is ready.\nPlease bring your receipt."]
        let returns = ["keyword": "/return", "name": "Returns", "text": "Hi [name], we can exchange it on [day]."]
        let hours = ["keyword": "/hours", "name": "Hours", "text": "We are open from 9 to 5."]
        let secret = ["keyword": "/skip", "name": "Keep local", "text": "Never include this example"]
        let data = try JSONSerialization.data(withJSONObject: ["asks": [], "snippets": [pickup, returns, hours, secret]])
        app.launchEnvironment["SELLER"] = String(decoding: data, as: UTF8.self)
        app.launchArguments = ["-samples","YES","-welcomed","YES","-AppleLanguages","(en)"]
        app.launch()
        XCTAssertTrue(tag("reply-files").waitForExistence(timeout: 10))
        tag("reply-files").tap()
        app.buttons["Share replies"].firstMatch.tap()
        let rows = app.buttons.matching(identifier: "reply-row")
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 8))
        XCTAssertFalse(tag("share-file").exists)
        for i in 0..<3 { rows.element(boundBy: i).tap() }
        shot("Selected")
        tag("share-file").tap()
        XCTAssertTrue(app.descendants(matching: .any)["Save to Files"].firstMatch.waitForExistence(timeout: 5), String(app.debugDescription.suffix(3000)))
        app.descendants(matching: .any)["Save to Files"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Save"].firstMatch.waitForExistence(timeout: 8), String(app.debugDescription.suffix(2000)))
        shot("Save")
        app.buttons["Save"].firstMatch.tap()
        XCTAssertTrue(tag("share-file").waitForExistence(timeout: 12))
    }
    func testReceive() throws {
        try XCTSkipIf(app.state == .notRunning, "Run scripts/exchange.sh with the sender's file")
        app.activate()
        let rows = app.buttons.matching(identifier: "reply-row")
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 7), String(app.debugDescription.suffix(900)))
        XCTAssertEqual(rows.count, 3)
        XCTAssertFalse(tag("import-file").isEnabled)
        for i in 0..<3 { rows.element(boundBy: i).tap() }
        XCTAssertTrue(tag("more-room").waitForExistence(timeout: 3))
        shot("Selection exceeds limit")
        tag("more-room").tap()
        XCTAssertTrue(tag("buy").waitForExistence(timeout: 10))
        shot("StoreKit")
        app.buttons["Close"].firstMatch.tap()
        XCTAssertTrue(tag("more-room").waitForExistence(timeout: 4))
        rows.element(boundBy: 2).tap()
        XCTAssertTrue(tag("import-file").isEnabled)
        tag("import-file").tap()
        XCTAssertTrue(app.staticTexts["/pickup"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["/hours"].firstMatch.exists)
        XCTAssertTrue(tag("try").waitForExistence(timeout: 4), String(app.debugDescription.prefix(1000)))
        tag("try").tap()
        XCTAssertTrue(tag("practice").waitForExistence(timeout: 5))
        tag("practice").tap()
        XCTAssertTrue(tag("tile-/pickup").waitForExistence(timeout: 10), String(app.debugDescription.suffix(1200)))
        tag("tile-/pickup").tap()
        let text = "Your order is ready.\nPlease bring your receipt."
        let typed = NSPredicate(format:"value == %@",text)
        expectation(for: typed, evaluatedWith: tag("practice"))
        waitForExpectations(timeout: 6)
        shot("Typed on recipient")
    }
}
