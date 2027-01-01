import StoreKitTest
import XCTest

/// What a person does: turn the keyboard on in Settings, type snippets with it, save one of their own, meet the limit.
/// And the pictures of the app's page in the store.
final class WalkTests: XCTestCase {
    private var app: XCUIApplication!
    private var shop: SKTestSession?
    private let settings = XCUIApplication(bundleIdentifier: "com.apple.Preferences")

    override func setUp() { continueAfterFailure = false }

    /// The pictures in another language (scripts/pictures.sh): its own invented address, email and the rest.
    private struct Words: Decodable { let address: String, type: String, samples: [String] }
    private lazy var words: Words = {
        let all = Bundle(for: Self.self).url(forResource: "samples", withExtension: "json").flatMap { try? JSONDecoder().decode([String: Words].self, from: Data(contentsOf: $0)) }
        return all?[ProcessInfo.processInfo.environment["PICTURES"] ?? "en"] ?? Words(address: "/addr", type: "lat", samples: [])
    }()

    private func start(_ arguments: [String] = [], samples: Bool = true) {
        app = XCUIApplication()
        if let seller { app.launchEnvironment["SELLER"] = seller }
        if !words.samples.isEmpty { app.launchEnvironment["SAMPLES"] = String(decoding: try! JSONEncoder().encode(words.samples), as: UTF8.self) }
        app.launchArguments = (samples ? ["-samples", "YES"] : []) + arguments
        app.launch()
    }

    /// The pictures for people who sell things: the replies and questions of store/sellers.json, as the app reads them.
    private var seller: String?

    private func keep(_ name: String, after pause: Double = 1) {
        Thread.sleep(forTimeInterval: pause)
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
    private func any(_ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }
    private func tap(_ id: String, _ seconds: TimeInterval = 15) {
        guard any(id).waitForExistence(timeout: seconds) else { stuck(id); return }
        any(id).tap()
    }
    /// A button by its words, once a menu that opens slowly shows it.
    private func press(_ label: String, in part: XCUIElementQuery? = nil) {
        let b = (part?.buttons ?? app.buttons)[label].firstMatch
        guard b.waitForExistence(timeout: 20) else { stuck(label.replacingOccurrences(of: " ", with: "-")); return }
        b.tap()
    }
    private func stuck(_ id: String) {
        keep("stuck-\(id)", after: 0)
        let tree = XCTAttachment(string: app.debugDescription); tree.name = "tree"; tree.lifetime = .keepAlways; add(tree)
        print("TREE", app.debugDescription.prefix(6000))
        XCTFail("\(id) did not appear")
    }
    private var written: String { any("practice").value as? String ?? "" }
    /// What stands in the field, as soon as it does: a busy simulator shows a tap's text late.
    private func expect(_ text: String, _ why: String, ignoringCase: Bool = false) {
        for _ in 0 ..< 20 { if ignoringCase ? written.lowercased() == text : written == text { return }; Thread.sleep(forTimeInterval: 0.3) }
        XCTAssertEqual(written, text, why)
    }

    /// On the practice screen, with Slashtype's keyboard up.
    private func practise(_ arguments: [String] = []) {
        start(["-open", "practice"] + arguments)
        if keyboardIsUp() { return }
        // Not on yet in this simulator: turned on in Settings, as a person does.
        start(["-open", "setup"])
        if any("open-settings").waitForExistence(timeout: 5) { turnOn() }
        start(["-open", "practice"] + arguments)
        if !keyboardIsUp() { stuck("slashtype-keyboard") }
    }
    /// Each opening of the keyboard once made it taller, until it covered the dialog it was typing into.
    private func keepsItsHeight() {
        guard any("bar-search").waitForExistence(timeout: 10) else { return }
        Thread.sleep(forTimeInterval: 1.5)
        let top = any("bar-search").frame.minY, screen = app.frame.height
        print("HEIGHT keyboard from", top, "of", screen)
        XCTAssertGreaterThan(top, screen * 0.58, "the keyboard keeps to its half of the screen")
    }
    private func keyboardIsUp() -> Bool {
        let field = any("practice")
        XCTAssertTrue(field.waitForExistence(timeout: 20))
        field.tap()
        for _ in 0 ..< 5 {
            if any("bar-search").waitForExistence(timeout: 6) || any("bar-grid").exists { return true }
            let next = app.buttons["Next keyboard"].firstMatch
            if next.exists { next.tap() } else if app.buttons["Emoji"].firstMatch.exists { app.buttons["Emoji"].firstMatch.tap() }
            // The globe has another name in every language of iOS and stands in the same place in all of them.
            else if !words.samples.isEmpty { app.coordinate(withNormalizedOffset: .init(dx: 0.095, dy: 0.957)).tap() }
            // The tip iOS shows once about swiping to type.
            if app.buttons["Continue"].firstMatch.exists { app.buttons["Continue"].firstMatch.tap() }
        }
        keep("no-keyboard", after: 0)
        return false
    }

    /// First open, and the keyboard turned on in Settings by the steps the app gives. Runs first (its name).
    func testA_TurnTheKeyboardOn() {
        // The unit tests opened the app before, so it is told that nobody saw the welcome yet.
        start(["-welcomed", "NO"], samples: false)
        XCTAssertTrue(any("welcome-setup").waitForExistence(timeout: 20))
        keep("01-welcome")
        any("welcome-setup").tap()
        turnOn()
        keep("04-on")
    }

    /// Keywords typed on a web page with Apple's own keyboard: the part of the app that works in Safari, turned on by the
    /// app's button as a person does (scripts/walk.sh serves UITests/Page).
    func testS_Safari() {
        start(["-welcomed", "YES"])
        app.buttons["Settings"].firstMatch.tap()
        tap("safari")
        keep("s1-screen")
        if !app.staticTexts["On in Safari"].waitForExistence(timeout: 3) {
        settings.launch()
        for name in ["Apps", "Safari", "Extensions", "Slashtype"] { print("SETTINGS", name, row(name)); Thread.sleep(forTimeInterval: 1.5) }
        keep("s2-by-hand", after: 1)
        let toggle = settings.switches["Allow Extension"].firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: 15))
        if toggle.value as? String != "1" { toggle.switches.firstMatch.exists ? toggle.switches.firstMatch.tap() : toggle.tap() }
        keep("s3-on", after: 2)
        for name in ["All Websites", "Other Websites"] where settings.staticTexts[name].waitForExistence(timeout: 3) {
            _ = row(name); keep("s4-websites", after: 1); _ = row("Allow", tries: 2); break
        }
        keep("s5-allowed", after: 1)
        app.activate()
        XCTAssertTrue(app.staticTexts["On in Safari"].waitForExistence(timeout: 10), "the app sees that it is on")
        keep("s6-seen")
        }

        let safari = XCUIApplication(bundleIdentifier: "com.apple.mobilesafari")
        safari.launch()
        safari.open(URL(string: "http://localhost:8123/form.html")!)
        let address = "48 Maple Street, Apt 3\nPortland, OR 97205"
        let one = safari.webViews.textFields["One line"].firstMatch
        if !one.waitForExistence(timeout: 40) { keep("stuck-page"); print("TREE", safari.debugDescription.prefix(6000)) }
        Thread.sleep(forTimeInterval: 4)
        func typed(_ field: XCUIElement, _ text: String, _ want: String, _ why: String) {
            for i in 0 ..< 5 where !safari.keyboards.firstMatch.exists || i == 0 { field.coordinate(withNormalizedOffset: .init(dx: 0.3, dy: 0.5)).tap(); Thread.sleep(forTimeInterval: 2) }
            if !safari.keyboards.firstMatch.exists { keep("stuck-keyboard"); print("TREE", safari.debugDescription.prefix(6000)) }
            safari.typeText(text)
            for _ in 0 ..< 20 where field.value as? String != want { Thread.sleep(forTimeInterval: 0.3) }
            keep("s-" + why.prefix(12).replacingOccurrences(of: " ", with: "-"))
            print("WEB", why, "|", field.value as? String ?? "nil")
            XCTAssertEqual(field.value as? String, want, why)
        }
        continueAfterFailure = true
        typed(one, "I am /late", "I am Running about 10 minutes late, sorry! See you soon.", "one line")
        typed(safari.webViews.textViews["More lines"].firstMatch, "/addr", address, "more lines")
        typed(safari.webViews.textViews["Rich text"].firstMatch, "/thanks", "Thank you so much, I really appreciate it!", "rich text")
        // On the keys of the screen, as a thumb does: the keyboard may make the first letter a capital by itself.
        let more = safari.webViews.textViews["More lines"].firstMatch
        more.coordinate(withNormalizedOffset: .init(dx: 0.9, dy: 0.85)).tap(); Thread.sleep(forTimeInterval: 1)
        safari.typeText("\n")
        func key(_ names: String...) {
            for name in names { let k = safari.keyboards.keys[name].firstMatch; if k.exists, k.isHittable { k.tap(); return }; let b = safari.keyboards.buttons[name].firstMatch; if b.exists, b.isHittable { b.tap(); return } }
            print("NOKEY", names, safari.keyboards.firstMatch.debugDescription.prefix(3000)); XCTFail("no key \(names)")
        }
        key("numbers", "more"); key("/"); keep("s-numbers", after: 0.5)
        key("letters", "more"); key("S", "s"); keep("s-offers", after: 1)
        key("i", "I"); key("g", "G")
        for _ in 0 ..< 10 where !(more.value as? String ?? "").hasSuffix("Maple Studio") { Thread.sleep(forTimeInterval: 0.3) }
        print("WEB keys |", more.value as? String ?? "nil")
        keep("s-keys")
        XCTAssertEqual(more.value as? String, address + "\nKind regards,\nEmma\nMaple Studio", "typed on the keys")
    }

    /// Taps a row of Settings, scrolling to it: first the list on the left (all there is on an iPhone), then the right one.
    private func row(_ name: String, tries: Int = 14) -> Bool {
        let e = settings.staticTexts[name].firstMatch
        _ = e.waitForExistence(timeout: 5)
        for i in 0 ..< tries {
            if e.exists, e.isHittable { e.tap(); return true }
            let x = i < 8 ? 0.15 : 0.7
            settings.coordinate(withNormalizedOffset: .init(dx: x, dy: 0.75)).press(forDuration: 0.05, thenDragTo: settings.coordinate(withNormalizedOffset: .init(dx: x, dy: 0.3)))
        }
        return false
    }

    private func turnOn() {
        if app.staticTexts["The keyboard is on"].waitForExistence(timeout: 3) { keep("02-already-on"); return }
        tap("open-settings")
        XCTAssertTrue(settings.wait(for: .runningForeground, timeout: 20))
        keep("02-settings", after: 3)
        if !settings.staticTexts["Keyboards"].firstMatch.waitForExistence(timeout: 6) {
            // Settings opened on its first page: the way the app gives for that.
            _ = row("Apps") && row("Slashtype")
            keep("02-settings-app", after: 2)
        }
        if row("Keyboards") {
            let toggle = settings.switches.firstMatch
            XCTAssertTrue(toggle.waitForExistence(timeout: 15))
            toggle.switches.firstMatch.exists ? toggle.switches.firstMatch.tap() : toggle.tap()
        } else {
            print("SETTINGS", settings.debugDescription.prefix(5000))
            settings.terminate(); settings.launch()
            XCTAssertTrue(row("General") && row("Keyboard") && row("Keyboards") && (row("Add New Keyboard...", tries: 2) || row("Add New Keyboard…", tries: 2)) && row("Slashtype"), "the keyboard can be added")
        }
        keep("03-settings-on", after: 2)
        XCTAssertFalse(settings.staticTexts["Allow Full Access"].exists, "it never asks for Full Access")
        app.activate()
        XCTAssertTrue(app.staticTexts["The keyboard is on"].waitForExistence(timeout: 15), "the app sees that the keyboard is on")
    }

    /// Also run with larger text in Settings. The first card stays readable and tappable,
    /// and a long press must not send anything, including a snippet marked Return.
    func testReadBeforeTyping() {
        practise()
        let card = any("tile-/addr")
        XCTAssertTrue(card.waitForExistence(timeout: 10))
        print("CARD address", card.frame, "screen", app.frame)
        XCTAssertGreaterThanOrEqual(card.frame.height, 74)
        keep("cards")
        let initial = written
        card.press(forDuration: 0.9)
        XCTAssertTrue(any("close-preview").waitForExistence(timeout: 5))
        XCTAssertEqual(written, initial)
        keep("full-address")
        tap("close-preview")
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        card.tap()
        let address = "48 Maple Street, Apt 3\nPortland, OR 97205"
        expect(address, "a tap after closing the preview still types the complete address once")
        let meeting = any("tile-/meet")
        if !meeting.isHittable { tap("folder-Work") }
        XCTAssertTrue(meeting.waitForExistence(timeout: 5))
        meeting.press(forDuration: 0.9)
        XCTAssertTrue(any("close-preview").waitForExistence(timeout: 5))
        keep("preview-return")
        tap("close-preview")
        expect(address, "holding a Return snippet must not add text or send the draft")
    }

    func testReadLongReply() throws {
        let reply = "我們已收到您的訂單，謝謝！\n" + String(repeating: "取貨時請出示訂單編號或這則訊息。\n", count: 6) + "週六也可以取貨。"
        let samples = [
            ["keyword": "/pickup", "name": "取貨通知", "text": reply],
            ["keyword": "/weekend-opening-hours", "name": "週末營業時間", "text": "週六上午十點到下午四點，週日休息。"],
            ["keyword": "/note", "name": "", "text": "請先確認您的收件地址。"],
            ["keyword": "/order", "name": "訂單編號", "text": "您好，請提供訂單編號，謝謝。"],
        ]
        let data = try JSONSerialization.data(withJSONObject: ["asks": [], "snippets": samples])
        seller = String(decoding: data, as: UTF8.self)
        practise(["-AppleLanguages", "(zh-Hant)"])
        let card = any("tile-/pickup")
        XCTAssertTrue(card.waitForExistence(timeout: 10))
        print("CARD pickup", card.frame, "screen", app.frame)
        keep("zh-cards")
        let initial = written
        card.press(forDuration: 0.9)
        let close = any("close-preview")
        XCTAssertTrue(close.waitForExistence(timeout: 5))
        let preview = any("reply-preview")
        XCTAssertTrue(preview.waitForExistence(timeout: 5))
        XCTAssertEqual(preview.value as? String, reply)
        keep("zh-preview")
        preview.swipeUp()
        keep("zh-scrolled")
        XCTAssertTrue(close.isHittable)
        close.tap()
        XCTAssertEqual(written, initial)
        card.tap()
        expect(reply, "tapping inserts the saved Chinese text, including line breaks")
    }

    func testReadLandscape() {
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        practise()
        let card = any("tile-/addr")
        XCTAssertTrue(card.waitForExistence(timeout: 10))
        print("CARD landscape", card.frame, "screen", app.frame)
        XCTAssertLessThanOrEqual(card.frame.maxY, any("key-space").frame.minY + 1, "the first card fits above the bottom keys")
        keep("landscape")
        let initial = written
        card.press(forDuration: 0.9)
        XCTAssertTrue(any("close-preview").waitForExistence(timeout: 5))
        keep("landscape-preview")
        tap("close-preview")
        XCTAssertEqual(written, initial)
        card.tap()
        expect("48 Maple Street, Apt 3\nPortland, OR 97205", "a tap in landscape types the complete address")
    }

    func testB_TapsAndKeywords() {
        practise()
        keep("05-tiles")
        tap("tile-/addr")
        expect("48 Maple Street, Apt 3\nPortland, OR 97205", "a tap types the whole snippet")
        app.buttons["Send"].firstMatch.tap()
        tap("key-abc")
        for k in ["key-slash", "key-l", "key-a", "key-t"] { tap(k) }
        keep("06-typing")
        expect("/lat", "the letters typed", ignoringCase: true)
        tap("key-e")
        expect("Running about 10 minutes late, sorry! See you soon.", "a typed keyword becomes its snippet")
        tap("key-space"); tap("key-slash"); tap("key-s")
        tap(any("chip-/sig").exists ? "chip-/sig" : "tile-/sig")
        expect("Running about 10 minutes late, sorry! See you soon. Kind regards,\nEmma\nMaple Studio", "a chosen match takes the place of what was typed")
        app.buttons["Send"].firstMatch.tap()
        if any("bar-grid").exists { tap("bar-grid") }
        tap("bar-search")
        for k in ["key-p", "key-o", "key-r", "key-t"] { tap(k) }
        keep("07-search")
        tap("key-return")
        expect("48 Maple Street, Apt 3\nPortland, OR 97205", "the search finds a word of the text")
        for _ in 0 ..< 3 { tap("key-delete") }
        expect("48 Maple Street, Apt 3\nPortland, OR 97", "delete takes one character each")
        keep("08-after")
    }

    /// A copied text saved with Apple's Paste button, set to press Return: one tap on the keyboard sends it.
    func testE_CopiedTextThatSendsItself() {
        practise()
        UIPasteboard.general.string = "Yes, still available"
        start()
        let paste = app.buttons["Paste"].firstMatch
        XCTAssertTrue(paste.waitForExistence(timeout: 15))
        keep("20-library-paste")
        paste.tap()
        if !any("save").waitForExistence(timeout: 10) { stuck("editor-after-paste") }
        XCTAssertEqual(any("text").value as? String, "Yes, still available", "the editor holds what was copied")
        let toggle = app.switches["enter"].firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        toggle.switches.firstMatch.exists ? toggle.switches.firstMatch.tap() : toggle.tap()
        XCTAssertEqual(toggle.value as? String, "1", "the switch is on")
        keep("21-editor-return")
        any("save").tap()
        XCTAssertTrue(app.staticTexts["Yes, still available"].firstMatch.waitForExistence(timeout: 10), "the new snippet is in the list")
        tap("try")
        XCTAssertTrue(keyboardIsUp())
        keep("22-tile-return")
        tap("tile-/yes")
        XCTAssertTrue(app.staticTexts["Yes, still available"].firstMatch.waitForExistence(timeout: 10), "the message went out by itself")
        expect("", "the field is empty again")
        keep("23-sent")
        tap("tile-/addr")
        expect("48 Maple Street, Apt 3\nPortland, OR 97205", "a snippet without it stays in the field")
    }

    /// Folders: made in the editor, chosen on the keyboard and in the app, renamed and removed; and a connected library's own page.
    func testF_Folders() {
        start()
        tap("new")
        tap("text", 40)
        any("text").typeText("Sold, sorry!")
        // Below the fold where the form is short, as on an iPad with the keyboard up.
        for _ in 0 ..< 3 where !any("folder").isHittable { any("text").swipeUp() }
        tap("folder")
        press("New folder")
        let name = app.alerts.textFields.firstMatch
        XCTAssertTrue(name.waitForExistence(timeout: 15))
        keepsItsHeight()
        name.tap()  // a slow Mac gives it the keyboard late
        name.typeText("Shop")
        press("Save", in: app.alerts)
        XCTAssertTrue(app.staticTexts["Shop"].firstMatch.waitForExistence(timeout: 15), "the snippet is in the new folder")
        keep("30-editor-folder")
        any("save").tap()
        tap("folder-Shop")
        XCTAssertTrue(app.staticTexts["Sold, sorry!"].firstMatch.waitForExistence(timeout: 15))
        XCTAssertFalse(app.staticTexts["Running late"].exists, "only this folder's snippets")
        keep("31-library-folder")
        tap("folder-Shop")
        press("Rename folder")
        XCTAssertTrue(name.waitForExistence(timeout: 15))
        keepsItsHeight()
        name.tap()
        name.typeText("s")
        press("Save", in: app.alerts)
        if !any("folder-Shops").waitForExistence(timeout: 15) { stuck("folder-Shops") }
        XCTAssertFalse(app.staticTexts["Running late"].exists, "the renamed folder stays the open one")
        keep("31-renamed-folder")
        tap("folder-Shops")
        press("Remove folder, keep snippets")
        XCTAssertTrue(any("folder-Shops").waitForNonExistence(timeout: 15), "removed")
        XCTAssertTrue(app.staticTexts["Sold, sorry!"].firstMatch.waitForExistence(timeout: 15), "its snippet stays")
        // Connected, but its key is gone: a new snippet is kept on the phone, and the person is told.
        start(["-sample-library", "YES"])
        tap("new", 40)
        tap("text", 40)
        any("text").typeText("Kept here")
        any("save").tap()
        press("OK", in: app.alerts)
        XCTAssertTrue(app.staticTexts["Kept here"].firstMatch.waitForExistence(timeout: 15), "a snippet the library did not take is on the phone")
        for _ in 0 ..< 4 where !app.staticTexts["Opening hours"].firstMatch.isHittable { app.swipeUp() }
        app.staticTexts["Opening hours"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["We are open from 9 to 5, Monday to Friday."].firstMatch.waitForExistence(timeout: 15), "a snippet of the connected library opens")
        keep("32-connected-snippet")
        practise()
        keepsItsHeight()
        tap("folder-Work")
        XCTAssertTrue(any("tile-/pay").waitForExistence(timeout: 15))
        XCTAssertFalse(any("tile-/addr").exists, "only this folder's tiles")
        keep("33-keyboard-folder")
        tap("folder-all")
        XCTAssertTrue(any("tile-/addr").waitForExistence(timeout: 15))
    }

    /// The replies for people who sell: as many as fit are ticked, one more meets the limit, and they land in a folder
    /// of their own, on the keyboard too.
    func testG_ReadyAnswers() {
        practise()
        start(["-answersAdded", "NO"])
        for _ in 0 ..< 4 where !any("answers").exists || !any("answers").isHittable { app.swipeUp() }
        keep("40-library-answers")
        tap("answers")
        XCTAssertTrue(any("answer-/yes").waitForExistence(timeout: 15))
        XCTAssertTrue(any("answer-/yes").isSelected && any("answer-/price").isSelected, "eight of ten are used, so two are ticked")
        XCTAssertFalse(any("answer-/fit").isSelected, "and no third")
        keep("41-answers")
        tap("answer-/fit")
        XCTAssertTrue(any("buy").waitForExistence(timeout: 15), "a third meets the limit")
        keep("42-answers-limit")
        press("Close")
        tap("answer-/price"); tap("answer-/fit")
        tap("add-answers")
        XCTAssertTrue(app.staticTexts["Still available"].firstMatch.waitForExistence(timeout: 15))
        XCTAssertTrue(app.staticTexts["Size and fit"].exists, "the one chosen instead")
        XCTAssertFalse(app.staticTexts["Lowest price"].exists, "not the one left out")
        keep("43-library-selling")
        tap("try")
        XCTAssertTrue(keyboardIsUp())
        keepsItsHeight()
        tap("folder-Selling")
        keep("44-keyboard")
        tap("tile-/yes")
        expect("Hi! Yes, it is still available. You can buy it right here and I will send it tomorrow.", "a tap types the reply")
    }

    /// The ready replies as someone new sees them, seven of the eight ticked beside a library's first three: the fifth
    /// picture for people who sell things, in each of their languages.
    func testH_ReadyAnswersPictures() {
        let first = (1 ... 3).map { "{\"name\": \"\($0)\", \"keyword\": \"/n\($0)\", \"text\": \"\($0)\"}" }.joined(separator: ",")
        seller = "{\"asks\": [], \"snippets\": [\(first)]}"
        for language in ["en", "de", "fr", "nl", "it", "es"] {
            start(["-answersAdded", "NO", "-open", "answers", "-AppleLanguages", "(\(language))"])
            XCTAssertTrue(any("add-answers").waitForExistence(timeout: 20), language)
            XCTAssertTrue(any("add-answers").isEnabled, "\(language): some are ticked")
            keep("\(language)-sell-05", after: 2)
        }
    }

    /// The replies for short-term rental hosts: as many as fit are ticked, one more meets the limit, and they land in
    /// the Hosting folder, on the keyboard too.
    func testI_HostAnswers() {
        practise()
        start(["-hostAnswersAdded", "NO"])
        for _ in 0 ..< 4 where !any("host-answers").exists || !any("host-answers").isHittable { app.swipeUp() }
        keep("45-library-host-answers")
        tap("host-answers")
        XCTAssertTrue(any("answer-/checkin").waitForExistence(timeout: 15))
        XCTAssertTrue(any("answer-/checkin").isSelected && any("answer-/wifi").isSelected, "eight of ten are used, so two are ticked")
        XCTAssertFalse(any("answer-/checkout").isSelected, "and no third")
        keep("46-host-answers")
        tap("answer-/checkout")
        XCTAssertTrue(any("buy").waitForExistence(timeout: 15), "a third meets the limit")
        press("Close")
        tap("answer-/wifi"); tap("answer-/checkout")
        tap("add-answers")
        XCTAssertTrue(app.staticTexts["Check-in & code"].firstMatch.waitForExistence(timeout: 15))
        XCTAssertTrue(app.staticTexts["Checkout steps"].exists, "the one chosen instead")
        XCTAssertFalse(app.staticTexts["Wi-Fi details"].exists, "not the one left out")
        keep("47-library-hosting")
        tap("try")
        XCTAssertTrue(keyboardIsUp())
        keepsItsHeight()
        tap("folder-Hosting")
        keep("48-keyboard-hosting")
        tap("tile-/checkout")
        expect("Checkout is tomorrow by 11:00 AM.\nBefore you leave:\n- Leave towels in the bath\n- Turn off lights and AC\n- Lock the front door\nSafe travels!", "a tap types the checkout reply")
    }

    /// New Year's wishes: near the top at their time of year, in a folder of their own once added, and gone from the list
    /// after it; out of season nothing is offered. The purchase begun on the App Store page opens the offer.
    func testJ_Wishes() {
        practise()
        start(["-today", "2026-12-30", "-wishes-newyear-2027", "NO"])
        XCTAssertTrue(any("wishes").waitForExistence(timeout: 20))
        keep("50-library-wishes")
        tap("wishes")
        XCTAssertTrue(any("answer-/happy").waitForExistence(timeout: 15))
        XCTAssertTrue(any("answer-/happy").isSelected && any("answer-/too").isSelected, "eight of ten are used, so two are ticked")
        keep("51-wishes")
        tap("add-answers")
        XCTAssertTrue(app.staticTexts["For everyone"].firstMatch.waitForExistence(timeout: 15))
        keep("52-library-new-year")
        tap("try")
        XCTAssertTrue(keyboardIsUp())
        keepsItsHeight()
        tap("folder-New Year")
        keep("53-keyboard-new-year")
        tap("tile-/too")
        expect("Thank you so much! Happy New Year to you too, and all the best to your family!", "a tap types the answer")
        start(["-today", "2026-07-01"])
        XCTAssertTrue(any("new").waitForExistence(timeout: 20))
        XCTAssertFalse(any("wishes").exists, "nothing in July")
        start(["-today", "2026-07-01", "-asked-in-store", "YES"])
        XCTAssertTrue(any("buy").waitForExistence(timeout: 20), "a purchase begun on the App Store page opens the offer")
        keep("54-offer")
    }

    /// The wishes as someone new sees them, for the App Store.
    func testK_WishesPictures() {
        let first = (1 ... 3).map { "{\"name\": \"\($0)\", \"keyword\": \"/n\($0)\", \"text\": \"\($0)\"}" }.joined(separator: ",")
        seller = "{\"asks\": [], \"snippets\": [\(first)]}"
        for language in ["en", "ko", "zh-Hant", "tr", "it", "ja", "ru", "de", "ar"] {
            start(["-today", "2026-12-30", "-wishes-newyear-2027", "NO", "-open", "wishes", "-AppleLanguages", "(\(language))"])
            XCTAssertTrue(any("add-answers").waitForExistence(timeout: 20), language)
            keep("\(language)-wishes", after: 2)
        }
    }

    /// Ramadan's, in the three languages that have them.
    func testL_RamadanPictures() {
        let first = (1 ... 3).map { "{\"name\": \"\($0)\", \"keyword\": \"/n\($0)\", \"text\": \"\($0)\"}" }.joined(separator: ",")
        seller = "{\"asks\": [], \"snippets\": [\(first)]}"
        for language in ["ar", "tr", "id"] {
            start(["-today", "2027-02-08", "-wishes-ramadan-2027", "NO", "-open", "wishes", "-AppleLanguages", "(\(language))"])
            XCTAssertTrue(any("add-answers").waitForExistence(timeout: 20), language)
            keep("\(language)-ramadan", after: 2)
        }
    }

    /// The first ten are free; the eleventh asks for the purchase, with the App Store's own price.
    func testC_TheLimit() throws {
        shop = try? SKTestSession(contentsOf: XCTUnwrap(Bundle(for: Self.self).url(forResource: "Slashtype", withExtension: "storekit")))
        shop?.disableDialogs = true
        shop?.clearTransactions()
        start()
        for (i, text) in ["Gate code 4821", "Wi-Fi: maple-guest"].enumerated() {
            tap("new")
            XCTAssertTrue(any("text").waitForExistence(timeout: 10))
            any("text").tap()
            any("text").typeText(text)
            if i == 0 { keep("09-editor") }
            any("save").tap()
            XCTAssertTrue(app.staticTexts[text].firstMatch.waitForExistence(timeout: 10), "the new snippet is in the list")
        }
        XCTAssertTrue(app.staticTexts["/gate"].exists, "a snippet without a keyword is given one")
        keep("10-library")
        tap("new")
        XCTAssertTrue(any("buy").waitForExistence(timeout: 15))
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS '19.99'")).firstMatch.waitForExistence(timeout: 30), "the App Store's price")
        keep("11-limit")
        // Buying itself is tested inside the app (ShopTests): from here Apple's sandbox asks for a sign-in.
    }

    /// Settings, and the connection to a Slashtype library up to the code (nothing is confirmed).
    func testD_Settings() {
        start(["-open", "settings"])
        XCTAssertTrue(any("connect").waitForExistence(timeout: 15))
        keep("13-settings")
        tap("connect")
        tap("copy-and-continue", 30)
        // slashtype.co opens over the code, which the button copied.
        keep("14-connect-page", after: 6)
    }

    func testStorePictures() {
        practise()
        print("SIZE tiles", any("bar-search").frame, any("key-abc").frame)
        tap("tile-" + words.address)
        expect(words.samples.first ?? "48 Maple Street, Apt 3\nPortland, OR 97205", "a tap types the whole snippet")
        tap("send")
        keep("store-01", after: 2)
        tap("key-abc")
        for k in ["slash"] + words.type.map(String.init) { tap("key-" + k) }
        print("SIZE letters", any("key-slash").frame, any("key-space").frame)
        keep("store-02", after: 2)
        start()
        XCTAssertTrue(any("new").waitForExistence(timeout: 15))
        keep("store-03", after: 2)
        start(["-open", "snippet"])
        XCTAssertTrue(any("text").waitForExistence(timeout: 15))
        keep("store-04", after: 2)
        start(["-open", "welcome"])
        XCTAssertTrue(any("welcome-setup").waitForExistence(timeout: 15))
        keep("store-05", after: 2)
    }

    /// A buyer's questions answered: with a tap, with a typed keyword, with a text of several lines.
    func testSellerPictures() throws {
        struct Reply: Decodable { let keyword: String, text: String }
        struct Words: Decodable { let snippets: [Reply] }
        let file = try Data(contentsOf: XCTUnwrap(Bundle(for: Self.self).url(forResource: "sellers", withExtension: "json")))
        let all = try XCTUnwrap(JSONSerialization.jsonObject(with: file) as? [String: Any])
        let mine = try JSONSerialization.data(withJSONObject: XCTUnwrap(all[ProcessInfo.processInfo.environment["PICTURES"] ?? "en"]))
        let replies = try JSONDecoder().decode(Words.self, from: mine).snippets
        seller = String(decoding: mine, as: UTF8.self)
        practise()
        func answer(_ n: Int) { tap("tile-" + replies[n].keyword); expect(replies[n].text, "a tap types the whole reply"); tap("send") }
        answer(0)
        keep("sell-01", after: 2)
        tap("key-abc")
        for c in replies[1].keyword.dropFirst().prefix(3).reduce(into: ["slash"], { $0.append(String($1)) }) { tap("key-" + c) }
        keep("sell-02", after: 2)
        for _ in 0 ..< 4 { tap("key-delete") }
        if any("bar-grid").exists { tap("bar-grid") }
        answer(1); answer(2)
        keep("sell-03", after: 2)
        start(["-open", "welcome"])
        XCTAssertTrue(any("welcome-setup").waitForExistence(timeout: 15))
        keep("sell-04", after: 2)
    }
}
