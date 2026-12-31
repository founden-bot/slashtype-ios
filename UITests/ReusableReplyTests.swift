import XCTest

/// End-to-end iPhone walkthrough: turn a real customer reply into a reusable snippet with `[blanks]`,
/// reuse it safely for Customer A and Customer B in both the app and the keyboard, and prove that an
/// interruption (backgrounding or cancelling) never leaks the previous customer's details.
final class ReusableReplyTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() { continueAfterFailure = false }

    private func any(_ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }

    private func tap(_ id: String, timeout: TimeInterval = 15) {
        let el = any(id)
        XCTAssertTrue(el.waitForExistence(timeout: timeout), "\(id) did not appear")
        el.tap()
    }

    private func keep(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    private func keyboardIsUp() -> Bool {
        let field = any("practice")
        XCTAssertTrue(field.waitForExistence(timeout: 20))
        field.tap()
        for _ in 0 ..< 5 {
            if any("bar-search").waitForExistence(timeout: 6) || any("bar-grid").exists { return true }
            let next = app.buttons["Next keyboard"].firstMatch
            if next.exists { next.tap() } else if app.buttons["Emoji"].firstMatch.exists { app.buttons["Emoji"].firstMatch.tap() }
            if app.buttons["Continue"].firstMatch.exists { app.buttons["Continue"].firstMatch.tap() }
        }
        return false
    }

    func testTurnReplyIntoReusableAndReuseSafelyAcrossInterruption() {
        // 1. Copy a real reply sent to Customer A ("Sarah", "#4821", "3:00 PM")
        UIPasteboard.general.string = "Hi Sarah, your order #4821 is ready at 3:00 PM."

        app = XCUIApplication()
        app.launchArguments = ["-samples", "YES", "-welcomed", "YES"]
        app.launch()

        // 2. Tap Apple's Paste button to turn that sent reply into a reusable snippet
        let paste = app.buttons["Paste"].firstMatch
        XCTAssertTrue(paste.waitForExistence(timeout: 15))
        paste.tap()
        XCTAssertTrue(any("make-blank").waitForExistence(timeout: 10))

        // 3. Turn "Sarah", "#4821", and "3:00 PM" into [name], [order], [time] using only touch taps
        tap("make-blank")
        XCTAssertTrue(app.buttons["Sarah"].firstMatch.waitForExistence(timeout: 10))
        app.buttons["Sarah"].firstMatch.tap()
        tap("preset-name")
        tap("make-blank-apply")

        XCTAssertTrue(app.buttons["#4821"].firstMatch.waitForExistence(timeout: 10))
        app.buttons["#4821"].firstMatch.tap()
        tap("preset-order")
        tap("make-blank-apply")

        XCTAssertTrue(app.buttons["3:00"].firstMatch.waitForExistence(timeout: 10))
        app.buttons["3:00"].firstMatch.tap()
        app.buttons["PM"].firstMatch.tap()
        tap("preset-time")
        tap("make-blank-apply")

        keep("reusable-01-make-blanks")
        tap("make-blank-done")

        XCTAssertTrue(any("editor-blanks-summary").waitForExistence(timeout: 8))
        keep("reusable-02-editor-blanks")

        // Give it a memorable keyword /ready and save
        tap("keyword")
        any("keyword").typeText("/ready")
        tap("save")

        // 4. Tap the saved snippet -> opens safe per-customer FillReplyView (NOT template editor)
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "/ready")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 15))
        row.tap()
        XCTAssertTrue(any("fill-name").waitForExistence(timeout: 10))

        // 5. Start filling for Customer A ("Maria"), then test empty-blank refusal
        tap("fill-name")
        any("fill-name").typeText("Maria")
        tap("fill-copy")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "order")).firstMatch.waitForExistence(timeout: 5))

        // 6. Simulate real interruption: press Home (app goes to background) and return!
        XCUIDevice.shared.press(.home)
        Thread.sleep(forTimeInterval: 1.5)
        app.activate()
        XCTAssertTrue(any("fill-name").waitForExistence(timeout: 10))
        // Customer A's "Maria" MUST be wiped on interruption
        let afterInterrupt = any("fill-name").value as? String ?? ""
        XCTAssertFalse(afterInterrupt.contains("Maria"), "Previous customer name leaked after interruption: \(afterInterrupt)")
        keep("reusable-03-cleared-after-interruption")

        // 7. Fill cleanly for Customer B ("Devon", "#5199", "4:30 PM") and copy
        tap("fill-name")
        any("fill-name").typeText("Devon")
        tap("fill-order")
        any("fill-order").typeText("#5199")
        tap("fill-time")
        any("fill-time").typeText("4:30 PM")
        XCTAssertEqual(any("fill-preview").label, "Hi Devon, your order #5199 is ready at 4:30 PM.")
        keep("reusable-04-filled-customer-b")
        tap("fill-copy")

        // Verify copy confirmation and immediate wipe of Customer B's inputs (without cross-process paste prompt)
        XCTAssertTrue(app.staticTexts["Copied. Fields cleared for the next customer."].firstMatch.waitForExistence(timeout: 8))
        let afterCopy = any("fill-name").value as? String ?? ""
        XCTAssertFalse(afterCopy.contains("Devon"), "Customer B details remained after copy: \(afterCopy)")

        tap("fill-close")

        // 8. Verify the Slashtype keyboard fills blanks inline AND clears on cancel/interruption
        tap("try")
        XCTAssertTrue(keyboardIsUp())
        tap("tile-/ready")
        XCTAssertTrue(any("bar-fill-field").waitForExistence(timeout: 10))
        keep("reusable-05-keyboard-fill")

        // Type Customer C's name ("Aria"), then cancel (simulating interruption) -> nothing inserted!
        for k in ["key-a", "key-r", "key-i", "key-a"] { tap(k) }
        tap("bar-close")
        XCTAssertEqual(any("practice").value as? String ?? "", "", "Cancelling fill mode must not insert partial or raw text")

        // Re-tap /ready -> must start completely blank with zero trace of "Aria"
        tap("tile-/ready")
        XCTAssertTrue(any("bar-fill-field").waitForExistence(timeout: 10))
        for k in ["key-l", "key-i", "key-a", "key-m"] { tap(k) }
        tap("bar-fill-action") // Next -> order
        tap("key-123"); tap("key-9"); tap("key-0"); tap("key-2")
        tap("bar-fill-action") // Next -> time
        tap("key-123"); tap("key-5"); tap("key-abc"); tap("key-p"); tap("key-m")
        keep("reusable-06-keyboard-filled-final")
        tap("bar-fill-action") // Insert!

        for _ in 0 ..< 20 {
            if (any("practice").value as? String) == "Hi Liam, your order 902 is ready at 5pm." { break }
            Thread.sleep(forTimeInterval: 0.3)
        }
        XCTAssertEqual(any("practice").value as? String, "Hi Liam, your order 902 is ready at 5pm.")
        keep("reusable-07-keyboard-inserted")
    }
}
