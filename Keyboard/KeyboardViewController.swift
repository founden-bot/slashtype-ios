import UIKit

/// Slashtype's keyboard. It opens on the snippets (a tap types one); its letters type like any keyboard, and a typed
/// "/keyword" becomes its snippet. Snippets with `[blanks]` ask for each customer detail inline before inserting, and
/// wipe those details immediately on insert, cancel, keyboard hide, or switching fields. It asks for no Full Access, so
/// iOS gives it no network: what is typed on it goes to the app being typed in and nowhere else.
@objc(KeyboardViewController)
final class KeyboardViewController: UIInputViewController {
    private enum Mode { case snippets, letters }

    /// Holds everything the keyboard shows, pinned to the four edges of iOS's own view.
    private let board = UIView()
    private let bar = BarView()
    private let tiles = SnippetsView()
    private let letters = LettersView()
    private var mode = Mode.snippets
    /// What was typed into the keyboard's own search field; nil while the letters go to the app.
    private var query: String?
    /// Volatile in-memory fill session for a snippet with `[blanks]`; never persisted and wiped on any interruption.
    private var filling: BlankFillSession?
    private var library = SharedLibrary()
    private var snippets: [Snippet] = []
    private var keywords: Set<String> = []
    private var folders: [String] = []
    /// The folder the tiles are of; nil is all of them, as each time the keyboard opens.
    private var folder: String?
    private var height: NSLayoutConstraint?
    private var lastSpace = Date.distantPast
    /// The person pressed Shift themselves: it stays as they left it until the next letter.
    private var shiftChosen = false

    /// iOS gave more height than the letters need: snippets stand above them.
    private var roomy = false
    private var emptyMessage = ""

    override func viewDidLoad() {
        super.viewDidLoad()
        [bar, tiles, letters].forEach(board.addSubview)
        askForHeight()
        let wire: (KeyButton) -> Void = { [unowned self] b in b.addTarget(self, action: #selector(handleInputModeList(from:with:)), for: .allTouchEvents) }
        letters.globe = wire
        tiles.globe = wire
        letters.onKey = { [unowned self] in press($0, longDelete: letters.deleting.isLong) }
        letters.onReplace = { [unowned self] typed, other in
            if filling != nil {
                filling?.replaceLast(typed, with: other)
            } else if query != nil {
                if query!.hasSuffix(typed) { query!.removeLast(); query! += other }
            } else if before.hasSuffix(typed) {
                // Not when the letter just completed a keyword and its snippet stands there.
                textDocumentProxy.deleteBackward()
                textDocumentProxy.insertText(other)
            }
            refresh()
        }
        // The language of the letters on the keys: iOS starts an empty field at the right for Arabic and Hebrew.
        letters.onAlphabet = { [unowned self] in primaryLanguage = $0.language }
        primaryLanguage = letters.alphabet.language
        tiles.onKey = { [unowned self] in press($0, longDelete: tiles.deleting.isLong) }
        tiles.onPick = { [unowned self] in mode == .letters ? pick($0) : insert($0) }
        bar.onPick = { [unowned self] in pick($0) }
        bar.onFolder = { [unowned self] in folder = $0; refresh() }
        bar.onSearch = { [unowned self] in if query == nil && filling == nil { query = ""; show(.letters) } }
        bar.onClose = { [unowned self] in query = nil; filling = nil; show(.snippets) }
        bar.onFillCycle = { [unowned self] in filling?.cycleField(); refresh() }
        bar.onFillAction = { [unowned self] in commitOrAdvanceFill() }
        registerForTraitChanges([UITraitVerticalSizeClass.self, UITraitPreferredContentSizeCategory.self]) { (c: KeyboardViewController, _: UITraitCollection) in c.view.setNeedsLayout() }
    }

    /// iOS takes a keyboard's height from what is laid out inside its view, so the board carries it, tied to the view's four
    /// edges. A height asked of the view itself, as up to 1.1's build 56, is passed over: iOS then used one of its own (452
    /// points on an iPhone) and added 228 more at each opening, until the keyboard covered the dialog it was typing into.
    /// One step below required, since iOS holds the view at other heights for a moment while it opens.
    private func askForHeight() {
        board.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(board)
        let wish = board.heightAnchor.constraint(equalToConstant: measures.height)
        wish.priority = .init(999)
        NSLayoutConstraint.activate([
            board.leadingAnchor.constraint(equalTo: view.leadingAnchor), board.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            board.topAnchor.constraint(equalTo: view.topAnchor), board.bottomAnchor.constraint(equalTo: view.bottomAnchor), wish,
        ])
        height = wish
    }

    private var measures: Measures {
        .fitting(width: view.bounds.width, compactHeight: traitCollection.verticalSizeClass == .compact, pad: traitCollection.userInterfaceIdiom == .pad)
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        #if DEBUG
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
            guard let view = self?.view else { return }
            NSLog("SIZE keyboard %@ wants %.0f", NSCoder.string(for: view.frame), self?.measures.height ?? 0)
            for c in view.constraintsAffectingLayout(for: .vertical) { NSLog("SIZE by %@", "\(c)") }
        }
        #endif
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        let read = SharedLibrary.load()
        library = read ?? SharedLibrary()
        snippets = library.all
        keywords = Set(snippets.map(\.keyword))
        folders = library.folders
        folder = nil
        emptyMessage = read == nil ? String(localized: "Open the Slashtype app once, and your snippets are here.") : String(localized: "No snippets yet. Add your first one in the Slashtype app.")
        letters.showsGlobe = needsInputModeSwitchKey
        tiles.showsGlobe = needsInputModeSwitchKey
        query = nil
        // Always start clean when the keyboard opens: never carry over a previous customer's details.
        filling = nil
        letters.wantsLatin = [.emailAddress, .URL, .asciiCapable].contains(textDocumentProxy.keyboardType ?? .default)
        show(.snippets)
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        tiles.closePreview()
        // Wipe any in-progress customer fill details immediately on app switch, lock, call, or keyboard dismiss.
        filling = nil
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let size = view.bounds.size
        let m = measures
        if let height, height.constant != m.height { height.constant = m.height }
        letters.measures = m
        tiles.measures = m
        bar.frame = CGRect(x: 0, y: 0, width: size.width, height: m.bar)
        arrange()
    }

    /// The letters keep their size and stand at the bottom, as on any keyboard. Room above them shows snippets.
    private func arrange() {
        let size = view.bounds.size, m = measures, own = m.height - m.bar
        let spare = size.height - m.height, wasRoomy = roomy
        roomy = mode == .letters && filling == nil && spare >= tiles.rowHeight
        letters.frame = CGRect(x: 0, y: max(m.bar, size.height - own), width: size.width, height: min(own, max(0, size.height - m.bar)))
        tiles.frame = CGRect(x: 0, y: m.bar, width: size.width, height: roomy ? spare : max(0, size.height - m.bar))
        tiles.hidesKeys = roomy
        tiles.isHidden = mode == .letters && !roomy
        if roomy != wasRoomy { refresh() }
    }

    override func textDidChange(_ textInput: UITextInput?) {
        super.textDidChange(textInput)
        // While filling blanks, typing stays inside the keyboard; any change to the host text field means the user
        // switched chats or tapped another field, so wipe the previous customer's details immediately.
        if let session = filling, session.hostChanged(before: before, after: after) {
            filling = nil
            show(.snippets)
            return
        }
        refresh()
    }

    // MARK: What is on screen

    private func show(_ mode: Mode) {
        tiles.closePreview()
        self.mode = mode
        letters.isHidden = mode != .letters
        if mode == .letters { letters.show(.letters) }
        arrange()
        refresh()
    }

    private func refresh() {
        if let session = filling {
            let action = session.isLast ? String(localized: "insert") : String(localized: "next")
            letters.returnTitle = action
            if letters.shift != .locked, !shiftChosen { letters.shift = session.currentValue.isEmpty ? .once : .off }
            bar.wide = true
            bar.show(
                .fill(
                    step: session.index + 1,
                    total: session.blanks.count,
                    label: session.current.label,
                    value: session.currentValue,
                    warning: session.warning,
                    action: action,
                    ready: session.isLast ? session.canCommit : !session.currentValue.trimmingCharacters(in: .whitespaces).isEmpty
                ),
                offers: []
            )
            return
        }
        letters.returnTitle = query == nil ? returnTitle : String(localized: "insert")
        if letters.shift != .locked, !shiftChosen { letters.shift = query == nil && startsSentence ? .once : .off }
        bar.wide = roomy
        var above = mode == .letters ? byUse : snippets
        if let query {
            let found = query.isEmpty ? byUse : snippets.filter { $0.matches(query) }
            above = found
            bar.show(.search(query), offers: roomy ? [] : query.isEmpty ? recent : Array(found.prefix(12)))
        } else if mode == .letters {
            let found = KeywordRule.offers(for: KeywordRule.word(endingIn: before), in: snippets)
            if !found.isEmpty { above = found }
            roomy ? bar.show(.browse, offers: []) : bar.show(.typing, offers: found.isEmpty ? recent : Array(found.prefix(12)))
        } else {
            if let folder { above = snippets.filter { $0.folder == folder } }
            bar.show(folders.isEmpty ? .browse : .folders(folders, chosen: folder), offers: [])
        }
        tiles.message = snippets.isEmpty ? emptyMessage : ""
        tiles.snippets = above
    }

    private var before: String { textDocumentProxy.documentContextBeforeInput ?? "" }
    private var after: String { textDocumentProxy.documentContextAfterInput ?? "" }

    private var startsSentence: Bool {
        guard textDocumentProxy.autocapitalizationType != UITextAutocapitalizationType.none else { return false }
        let text = before
        if text.isEmpty || text.last?.isNewline == true { return true }
        guard text.last == " ", let end = text.last(where: { $0 != " " }) else { return false }
        return ".!?".contains(end)
    }

    private var returnTitle: String? {
        switch textDocumentProxy.returnKeyType {
        case .go: String(localized: "go")
        case .search, .google, .yahoo: String(localized: "search")
        case .send: String(localized: "send")
        case .done: String(localized: "done")
        case .next: String(localized: "next")
        case .join: String(localized: "join")
        case .continue: String(localized: "continue")
        default: nil
        }
    }

    // MARK: Keys

    private func press(_ key: Key, longDelete: Bool) {
        switch key {
        case .character(let c): type(letters.output(c))
        case .space: space()
        case .enter:
            if filling != nil {
                commitOrAdvanceFill()
                return
            } else if let query {
                if let first = snippets.first(where: { $0.matches(query) }), !query.isEmpty { pick(first) }
            } else {
                type("\n")
            }
        case .delete:
            if filling != nil {
                filling?.backspace(byWord: longDelete)
            } else if query != nil {
                query!.isEmpty ? () : (_ = query!.removeLast())
            } else {
                delete(byWord: longDelete)
            }
        case .shift: letters.shift = letters.shift == .off ? .once : .off; shiftChosen = true; return
        case .symbols: letters.show(.symbols); return
        case .moreSymbols: letters.show(.more); return
        case .letters: mode == .letters ? letters.show(.letters) : show(.letters); return
        case .alphabet: letters.nextAlphabet(); return
        case .snippets: filling = nil; show(.snippets); return
        case .globe: return
        }
        shiftChosen = false
        refresh()
    }

    private func type(_ text: String) {
        if filling != nil {
            if text != "\n" { filling?.append(text) }
            if letters.shift == .once { letters.shift = .off }
            return
        }
        if query != nil { query! += text == "\n" ? "" : text; return }
        guard let c = text.first else { return }
        if let m = KeywordRule.match(typing: c, after: before, keywords: keywords), let s = snippets.first(where: { $0.keyword == m.keyword }) {
            insert(s, erasing: m.erase, then: m.replay ? text : nil)
            return
        }
        textDocumentProxy.insertText(text)
        if letters.shift == .once { letters.shift = .off }
        // A slash or an apostrophe is followed by a letter.
        if letters.page != .letters, text == "/" || text == "'" { letters.show(.letters) }
    }

    private func space() {
        if filling != nil { filling?.append(" "); return }
        if query != nil { query! += " "; return }
        let text = before
        if Date().timeIntervalSince(lastSpace) < 0.5, text.hasSuffix(" "), let c = text.dropLast().last, c.isLetter || c.isNumber {
            textDocumentProxy.deleteBackward()
            textDocumentProxy.insertText(". ")
            lastSpace = .distantPast
        } else {
            type(" ")
            lastSpace = Date()
        }
        if letters.page != .letters { letters.show(.letters) }
    }

    private func delete(byWord: Bool) {
        guard byWord else { textDocumentProxy.deleteBackward(); return }
        let text = before
        let spaces = text.reversed().prefix { $0.isWhitespace }.count
        let word = text.dropLast(spaces).reversed().prefix { !$0.isWhitespace }.count
        for _ in 0 ..< max(1, min(spaces + word, 40)) { textDocumentProxy.deleteBackward() }
    }

    // MARK: Snippets

    /// One chosen from the strip: it takes the place of the word that found it.
    private func pick(_ s: Snippet) {
        if query != nil {
            query = nil
            insert(s)
            if filling == nil { show(.snippets) }
            return
        }
        let word = KeywordRule.word(endingIn: before)
        let found = KeywordRule.offers(for: word, in: snippets).contains(s)
        insert(s, erasing: found ? word.count : 0)
        refresh()
    }

    private func insert(_ s: Snippet, erasing: Int = 0, then afterText: String? = nil) {
        let blanks = BlankFill.uniqueBlanks(in: s.text)
        if !blanks.isEmpty {
            let typedKeyword = erasing > 0 ? String(before.suffix(erasing)) : nil
            filling = BlankFillSession(
                snippet: s,
                blanks: blanks,
                typedKeyword: typedKeyword,
                trailing: afterText,
                hostBefore: before,
                hostAfter: after
            )
            query = nil
            shiftChosen = false
            show(.letters)
            return
        }
        for _ in 0 ..< erasing { textDocumentProxy.deleteBackward() }
        // A keyboard without Full Access cannot read the clipboard, so the cursor waits where it belongs, to paste it.
        let text = s.text.contains("{cursor}") ? s.text : s.text.replacingOccurrences(of: "{clipboard}", with: "{cursor}")
        let filled = Placeholders.fill(text, clipboard: "")
        textDocumentProxy.insertText(filled.text)
        if filled.cursorBack > 0 { textDocumentProxy.adjustTextPosition(byCharacterOffset: -filled.cursorBack) }
        // Return takes the place of a space or Return that ended the keyword. Not when the person still has to write inside it.
        let sends = s.enter == true && filled.cursorBack == 0
        if let afterText, !(sends && afterText.allSatisfy(\.isWhitespace)) { textDocumentProxy.insertText(afterText) }
        // A moment later: apps such as web chats take the text in first, and then what Return does with it.
        if sends { DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in self?.textDocumentProxy.insertText("\n") } }
        remember(s)
    }

    private func commitOrAdvanceFill() {
        guard var session = filling else { return }
        switch session.advanceOrCommit() {
        case .moved, .needs:
            filling = session
            shiftChosen = false
            letters.show(.letters)
            refresh()
        case .ready(let filled):
            // Wipe the volatile session before touching the host field so nothing can linger if the host reacts immediately.
            filling = nil
            shiftChosen = false
            if let kw = session.typedKeyword, !kw.isEmpty, before.hasSuffix(kw) {
                for _ in 0 ..< kw.count { textDocumentProxy.deleteBackward() }
            }
            textDocumentProxy.insertText(filled.text)
            if filled.cursorBack > 0 { textDocumentProxy.adjustTextPosition(byCharacterOffset: -filled.cursorBack) }
            if let trailing = session.trailing, !trailing.isEmpty { textDocumentProxy.insertText(trailing) }
            // Never auto-send with Return after filling customer blanks: the person checks the finished message first.
            remember(session.snippet)
            show(.snippets)
        }
    }

    private var recent: [Snippet] { Array(byUse.prefix(8)) }

    /// The last ones used first, kept in the keyboard's own settings on this device.
    private var byUse: [Snippet] {
        let used = UserDefaults.standard.stringArray(forKey: "recent") ?? []
        let known = used.compactMap { k in snippets.first { $0.keyword == k } }
        return known + snippets.filter { !used.contains($0.keyword) }
    }

    private func remember(_ s: Snippet) {
        let used = (UserDefaults.standard.stringArray(forKey: "recent") ?? []).filter { $0 != s.keyword }
        UserDefaults.standard.set(Array(([s.keyword] + used).prefix(12)), forKey: "recent")
    }
}

/// Lets the keys click like the iPhone's own when the person has keyboard clicks on.
extension UIInputView: @retroactive UIInputViewAudioFeedback {
    public var enableInputClicksWhenVisible: Bool { true }
}
