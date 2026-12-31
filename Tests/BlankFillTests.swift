import XCTest
@testable import Slashtype

final class BlankFillTests: XCTestCase {
    func testBlanksGrammarMatchesCrossPlatformRules() {
        let text = "Hi [name], order [order number] arrives in [2 to 3 days].\n[URGENT] Keep [sic], client[s], [link](https://x.com), and お客様[名前]."
        let found = BlankFill.uniqueBlanks(in: text)
        XCTAssertEqual(found.map(\.raw), ["[name]", "[order number]", "[2 to 3 days]", "[名前]"])

        // Whole-snippet bracket mark is never a blank
        XCTAssertEqual(BlankFill.uniqueBlanks(in: "[inaudible]"), [])
        // All-caps opener is not a blank
        XCTAssertEqual(BlankFill.uniqueBlanks(in: "[URGENT] Please check [order]"), [BlankField(raw: "[order]", label: "order")])
    }

    func testCleanLabelAndReplaceDetail() {
        XCTAssertEqual(BlankFill.cleanLabel("  name "), "name")
        XCTAssertEqual(BlankFill.cleanLabel("[pickup time]"), "pickup time")
        XCTAssertNil(BlankFill.cleanLabel("a"))
        XCTAssertNil(BlankFill.cleanLabel("sic"))
        XCTAssertNil(BlankFill.cleanLabel("1234"))

        let sent = "Hi Sarah, your order #4821 is ready at 3:00 PM. See you soon, Sarah!"
        let r1 = BlankFill.replaceDetail("Sarah", withLabel: "name", in: sent)
        XCTAssertEqual(r1?.count, 2)
        XCTAssertEqual(r1?.text, "Hi [name], your order #4821 is ready at 3:00 PM. See you soon, [name]!")

        // Replacing "name" must not touch the existing [name] blank
        XCTAssertNil(BlankFill.replaceDetail("name", withLabel: "customer", in: r1!.text))

        let r2 = BlankFill.replaceDetail("#4821", withLabel: "order", in: r1!.text)
        let r3 = BlankFill.replaceDetail("3:00 PM", withLabel: "time", in: r2!.text)
        XCTAssertEqual(r3?.text, "Hi [name], your order [order] is ready at [time]. See you soon, [name]!")
    }

    func testTokensAndSpanSelection() {
        let sent = "Hi Sarah, your order #4821 is ready at 3:00 PM."
        let tokens = BlankFill.tokens(in: sent)
        XCTAssertEqual(tokens.map(\.text), ["Hi", "Sarah", "your", "order", "#4821", "is", "ready", "at", "3:00", "PM"])

        let t300 = tokens[8], tPM = tokens[9]
        XCTAssertEqual(BlankFill.spanText(from: t300, to: tPM, in: sent, tokens: tokens), "3:00 PM")

        // Existing blanks stay intact, trailing punctuation like "," is not emitted as a chip, and spans cannot cross blanks
        let partial = "Hi [name], ready at 3:00 PM."
        let pTokens = BlankFill.tokens(in: partial)
        XCTAssertEqual(pTokens.map(\.text), ["Hi", "[name]", "ready", "at", "3:00", "PM"])
        XCTAssertTrue(pTokens[1].isBlank)
        XCTAssertNil(BlankFill.spanText(from: pTokens[0], to: pTokens[2], in: partial, tokens: pTokens))
    }

    func testRenderAndValidationKeepTemplateCleanAndSafe() {
        let template = "Hi [name], order [order] on {date format=\"yyyy-MM-dd\"}. Thanks [name]!{cursor}"
        let blanks = BlankFill.uniqueBlanks(in: template)
        XCTAssertEqual(blanks.map(\.raw), ["[name]", "[order]"])

        // Missing value detected
        XCTAssertEqual(BlankFill.firstIssue(in: blanks, values: [:]), .empty(blanks[0]))
        // Brackets inside input blocked
        XCTAssertEqual(
            BlankFill.firstIssue(in: blanks, values: ["[name]": "Maria", "[order]": "[#12]"]),
            .brackets(blanks[1])
        )

        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        let now = Date(timeIntervalSince1970: 1_798_718_400) // 2026-12-31 12:00:00 UTC

        // Customer A — even if Customer A's value looks like a placeholder token, it stays literal
        let a = BlankFill.render(
            template,
            values: ["[name]": "Maria", "[order]": "{date}"],
            now: now,
            clipboard: "",
            calendar: cal,
            locale: Locale(identifier: "en_US_POSIX")
        )
        XCTAssertEqual(a.text, "Hi Maria, order {date} on 2026-12-31. Thanks Maria!")
        XCTAssertEqual(a.cursorBack, 0)
        XCTAssertTrue(a.blanks.isEmpty)

        // Customer B — completely fresh, zero trace of Customer A
        let b = BlankFill.render(
            template,
            values: ["[name]": "Devon", "[order]": "#5199"],
            now: now,
            clipboard: "",
            calendar: cal,
            locale: Locale(identifier: "en_US_POSIX")
        )
        XCTAssertEqual(b.text, "Hi Devon, order #5199 on 2026-12-31. Thanks Devon!")
        XCTAssertFalse(b.text.contains("Maria"))
    }

    func testKeyboardBlankFillSessionAndInterruptionGuard() {
        let snippet = Snippet(keyword: "/ready", name: "Ready", text: "Hi [name], order [order] is ready.", enter: true)
        let blanks = BlankFill.uniqueBlanks(in: snippet.text)
        var session = BlankFillSession(
            snippet: snippet,
            blanks: blanks,
            typedKeyword: "/ready",
            trailing: nil,
            hostBefore: "Hey /ready",
            hostAfter: ""
        )

        // Host change detects switching customer thread
        XCTAssertFalse(session.hostChanged(before: "Hey /ready", after: ""))
        XCTAssertTrue(session.hostChanged(before: "Different chat", after: ""))

        // Type Customer A's first blank with typo correction & accented replacement
        session.append("Marix")
        session.backspace(byWord: false)
        session.append("a")
        session.replaceLast("a", with: "á")
        XCTAssertEqual(session.currentValue, "Mariá")
        XCTAssertEqual(session.advanceOrCommit(), .moved)
        XCTAssertEqual(session.current.label, "order")

        // Attempting to commit while second blank is empty is refused
        if case .needs(.empty(let field)) = session.advanceOrCommit() {
            XCTAssertEqual(field.label, "order")
        } else {
            XCTFail("Expected empty blank refusal")
        }

        // Entering brackets is refused
        session.append("[#42]")
        if case .needs(.brackets(let field)) = session.advanceOrCommit() {
            XCTAssertEqual(field.label, "order")
        } else {
            XCTFail("Expected bracket refusal")
        }

        // Clear word and enter valid order
        session.backspace(byWord: true)
        session.append("#5102")
        if case .ready(let filled) = session.advanceOrCommit() {
            XCTAssertEqual(filled.text, "Hi Mariá, order #5102 is ready.")
            XCTAssertTrue(filled.blanks.isEmpty)
        } else {
            XCTFail("Expected ready filled reply")
        }
        // Saved snippet remains completely unchanged
        XCTAssertEqual(snippet.text, "Hi [name], order [order] is ready.")
    }
}
