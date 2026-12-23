import UIKit

/// The keys for typing: letters in the person's own arrangement, numbers and signs, and a "/" of its own, since that is
/// how a keyword starts.
final class LettersView: UIView {
    enum Page { case letters, symbols, more }
    enum Shift { case off, once, locked }

    var onKey: (Key) -> Void = { _ in }
    /// The letter just typed becomes another one, chosen by holding its key.
    var onReplace: (_ typed: String, _ with: String) -> Void = { _, _ in }
    /// Set up by the controller: the globe key needs the controller's own handler.
    var globe: (KeyButton) -> Void = { _ in } { didSet { build() } }
    var showsGlobe = true { didSet { if oldValue != showsGlobe { build() } } }
    var measures = Measures.fitting(width: 390, compactHeight: false, pad: false) { didSet { setNeedsLayout() } }
    private(set) var page = Page.letters
    var shift = Shift.once { didSet { if oldValue != shift { showCase() } } }
    var returnTitle: String? { didSet { if oldValue != returnTitle { showReturn() } } }

    private var rows: [[KeyButton]] = []
    private let balloon = UILabel()
    private let choice = ChoiceView()
    private var holding: Timer?
    let deleting = Repeater()

    /// The person's own letters, and the Latin ones where those are others.
    private let alphabets = Alphabet.mine
    private(set) var alphabet = Alphabet.mine[0]
    /// An address or a link is written in Latin letters.
    var wantsLatin = false { didSet { use(alphabets.first { !wantsLatin || $0.isLatin } ?? alphabets[0]) } }
    var onAlphabet: (Alphabet) -> Void = { _ in }
    private static let symbolRows = ["1234567890", "-/:;()$&@\"", ".,?!'"]
    private static let moreRows = ["[]{}#%^*+=", "_\\|~<>€£¥•", ".,?!'"]

    override init(frame: CGRect) {
        super.init(frame: frame)
        isMultipleTouchEnabled = true
        balloon.textAlignment = .center
        balloon.font = .systemFont(ofSize: 32)
        balloon.layer.cornerRadius = Look.corner + 2
        balloon.layer.masksToBounds = true
        balloon.isHidden = true
        build()
    }

    required init?(coder: NSCoder) { nil }

    func show(_ page: Page) {
        guard page != self.page else { return }
        self.page = page
        build()
    }

    func nextAlphabet() { use(alphabets.first { $0 != alphabet } ?? alphabet) }

    private func use(_ other: Alphabet) {
        guard other != alphabet else { return }
        alphabet = other
        build()
        onAlphabet(other)
    }

    private func build() {
        deleting.stop()
        rows.flatMap { $0 }.forEach { $0.removeFromSuperview() }
        let source = page == .letters ? alphabet.rows : page == .symbols ? Self.symbolRows : Self.moreRows
        var made = source.map { $0.map { button(.character(String($0))) } }
        if page != .letters || alphabet.capitals { made[2].insert(button(page == .letters ? .shift : page == .symbols ? .moreSymbols : .symbols), at: 0) }
        made[2].append(button(.delete))
        var bottom = [button(page == .letters ? .symbols : .letters)]
        if showsGlobe { let g = button(.globe); globe(g); bottom.append(g) }
        if page == .letters, alphabets.count > 1 { bottom.append(button(.alphabet)) }
        bottom += [button(.character("/")), button(.space), button(.enter)]
        made.append(bottom)
        rows = made
        rows.flatMap { $0 }.forEach(addSubview)
        endChoice()
        [balloon, choice].forEach { $0.removeFromSuperview(); addSubview($0) }
        showCase(); showReturn()
        setNeedsLayout()
    }

    private func button(_ key: Key) -> KeyButton {
        let b = KeyButton(key)
        switch key {
        case .character(let c):
            b.show(text: c, size: 24)
            b.accessibilityLabel = c == "/" ? String(localized: "slash") : c
            b.accessibilityIdentifier = "key-" + c
        case .shift: b.fill = Look.special; b.show(symbol: "shift"); b.accessibilityLabel = String(localized: "shift"); b.accessibilityIdentifier = "key-shift"
        case .delete: b.fill = Look.special; b.show(symbol: "delete.left"); b.accessibilityLabel = String(localized: "delete"); b.accessibilityIdentifier = "key-delete"
        case .symbols: b.fill = Look.special; b.show(text: "123", size: 16); b.accessibilityLabel = String(localized: "numbers"); b.accessibilityIdentifier = "key-123"
        case .moreSymbols: b.fill = Look.special; b.show(text: "#+=", size: 16); b.accessibilityLabel = String(localized: "more symbols"); b.accessibilityIdentifier = "key-more"
        case .letters: b.fill = Look.special; b.show(text: alphabet.sign, size: 16); b.accessibilityLabel = String(localized: "letters"); b.accessibilityIdentifier = "key-abc"
        case .alphabet:
            let sign = alphabets.first { $0 != alphabet }?.sign ?? ""
            b.fill = Look.special; b.show(text: sign, size: 15); b.accessibilityLabel = sign; b.accessibilityIdentifier = "key-alphabet"
        case .snippets: break
        case .globe: b.fill = Look.special; b.show(symbol: "globe"); b.accessibilityLabel = String(localized: "Next keyboard"); b.accessibilityIdentifier = "key-globe"
        case .space: b.show(text: String(localized: "space"), size: 16); b.accessibilityLabel = String(localized: "space"); b.accessibilityIdentifier = "key-space"
        case .enter: b.fill = Look.special; b.show(symbol: "return"); b.accessibilityIdentifier = "key-return"
        }
        guard key != .globe else { return b }
        b.addTarget(self, action: #selector(down(_:)), for: .touchDown)
        b.addTarget(self, action: #selector(up(_:)), for: [.touchUpInside, .touchUpOutside, .touchCancel])
        b.addTarget(self, action: #selector(left(_:)), for: .touchDragExit)
        b.onMove = { [weak self] in self?.choice.point(at: $0) }
        if key == .shift { b.addTarget(self, action: #selector(lock), for: .touchDownRepeat) }
        return b
    }

    private func showCase() {
        for case let b in rows.flatMap({ $0 }) {
            if case .character(let c) = b.key, page == .letters, c != "/" { b.show(text: output(c), size: shift == .off || !alphabet.capitals ? 25 : 23) }
            if b.key == .shift {
                b.show(symbol: shift == .locked ? "capslock.fill" : shift == .once ? "shift.fill" : "shift")
                b.fill = shift == .off ? Look.special : Look.key
            }
            if case .character("/") = b.key, b.superview === self, rows.last?.contains(b) == true {
                b.fill = Look.redFill; b.ink = .white; b.show(text: "/", size: 24, weight: .bold)
                b.accessibilityIdentifier = "key-slash"
            }
        }
    }

    private func showReturn() {
        guard let b = rows.last?.last else { return }
        if let returnTitle { b.show(text: returnTitle, size: 16); b.fill = Look.redFill; b.ink = .white } else { b.show(symbol: "return"); b.fill = Look.special; b.ink = Look.ink }
        b.accessibilityLabel = returnTitle ?? String(localized: "return")
    }

    /// What a character key types now.
    func output(_ c: String) -> String { page == .letters && shift != .off ? alphabet.upper(c) : c }

    @objc private func down(_ b: KeyButton) {
        UIDevice.current.playInputClick()
        endChoice()
        if case .character(let c) = b.key {
            let typed = output(c)
            raise(b, typed)
            let more = alphabet.under(c)
            if !more.isEmpty {
                holding = Timer.scheduledTimer(withTimeInterval: 0.45, repeats: false) { [weak self, weak b] _ in
                    guard let self, let b else { return }
                    balloon.isHidden = true
                    choice.open(over: b.capFrame, in: bounds, letters: [typed] + more.map { typed == c ? String($0) : self.alphabet.upper(String($0)) })
                }
            }
        }
        if b.key == .delete { deleting.start { [weak self] in self?.onKey(.delete) } }
        onKey(b.key)
    }

    @objc private func up(_ b: KeyButton) {
        if b.key == .delete { deleting.stop() }
        balloon.isHidden = true
        if !choice.isHidden, let picked = choice.picked, let typed = choice.letters.first, picked != typed { onReplace(typed, picked) }
        endChoice()
    }

    /// The finger slid off the key: only an open choice of letters goes on.
    @objc private func left(_ b: KeyButton) {
        guard choice.isHidden else { return }
        deleting.stop()
        balloon.isHidden = true
        endChoice()
    }

    private func endChoice() { holding?.invalidate(); holding = nil; choice.isHidden = true }

    @objc private func lock() { shift = .locked }

    private func raise(_ b: KeyButton, _ text: String) {
        guard traitCollection.userInterfaceIdiom == .phone, rows.last?.contains(b) != true else { return }
        balloon.text = text
        balloon.textColor = Look.ink
        balloon.backgroundColor = traitCollection.userInterfaceStyle == .dark ? UIColor(white: 0.42, alpha: 1) : .white
        let cap = b.capFrame
        let w = cap.width + 18
        balloon.frame = CGRect(x: min(max(cap.midX - w / 2, 1), bounds.width - w - 1), y: cap.minY - 46, width: w, height: 50)
        balloon.isHidden = false
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let m = measures, left = m.side, width = bounds.width - m.side * 2
        let unit = width / CGFloat(max(10, rows.first?.count ?? 10))
        for (i, row) in rows.enumerated() {
            let y = CGFloat(i) * m.row
            func place(_ b: KeyButton, _ x: CGFloat, _ w: CGFloat) {
                b.frame = CGRect(x: x, y: y, width: w, height: m.row)
                b.inset = UIEdgeInsets(top: m.gapY / 2, left: m.gapX / 2, bottom: m.gapY / 2, right: m.gapX / 2)
            }
            if i < 2 {
                let start = left + (width - unit * CGFloat(row.count)) / 2
                for (n, b) in row.enumerated() { place(b, start + CGFloat(n) * unit, unit) }
            } else if i == 2 {
                // Letters without capitals have no Shift on the left.
                let edge = unit * 1.4, shifts = page != .letters || alphabet.capitals, before = shifts ? edge : 0
                let inner = row.dropFirst(shifts ? 1 : 0).dropLast(), room = width - edge - before
                let w = page == .letters ? min(unit, room / CGFloat(inner.count)) : room / CGFloat(inner.count)
                if shifts { place(row[0], left, edge) }
                place(row[row.count - 1], left + width - edge, edge)
                let start = left + before + (room - w * CGFloat(inner.count)) / 2
                for (n, b) in inner.enumerated() { place(b, start + CGFloat(n) * w, w) }
            } else {
                let enter = unit * 2.4, small = unit * 1.25
                var x = left
                for b in row {
                    let w = b.key == .space ? width - enter - small * CGFloat(row.count - 2) : b.key == .enter ? enter : small
                    place(b, x, w); x += w
                }
            }
        }
    }
}

/// The row of letters over a key that is held: the finger slides to one and lets go.
private final class ChoiceView: UIView {
    private(set) var letters: [String] = []
    private var labels: [UILabel] = []
    private var chosen = 0

    var picked: String? { letters.indices.contains(chosen) ? letters[chosen] : nil }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isHidden = true
        isUserInteractionEnabled = false
        layer.cornerRadius = Look.corner + 2
        layer.shadowOpacity = 0.25
        layer.shadowRadius = 6
        layer.shadowOffset = CGSize(width: 0, height: 2)
    }

    required init?(coder: NSCoder) { nil }

    /// The first letter stands over the key itself; the others go on towards the wider side.
    func open(over key: CGRect, in all: CGRect, letters: [String]) {
        self.letters = letters
        labels.forEach { $0.removeFromSuperview() }
        backgroundColor = traitCollection.userInterfaceStyle == .dark ? UIColor(white: 0.32, alpha: 1) : .white
        let w = min(max(key.width, 34), (all.width - 8) / CGFloat(letters.count)), h: CGFloat = 46
        let toLeft = key.midX > all.midX
        let x = toLeft ? key.midX + w / 2 - w * CGFloat(letters.count) : key.midX - w / 2
        frame = CGRect(x: min(max(x, 4), all.width - w * CGFloat(letters.count) - 4), y: key.minY - h - 4, width: w * CGFloat(letters.count), height: h)
        labels = letters.enumerated().map { n, letter in
            let l = UILabel(frame: CGRect(x: CGFloat(toLeft ? letters.count - 1 - n : n) * w, y: 0, width: w, height: h).insetBy(dx: 1, dy: 3))
            l.text = letter
            l.font = .systemFont(ofSize: 23)
            l.textAlignment = .center
            l.layer.cornerRadius = 6
            l.layer.masksToBounds = true
            addSubview(l)
            return l
        }
        chosen = 0
        mark()
        isHidden = false
    }

    func point(at p: CGPoint) {
        guard !isHidden, let near = labels.indices.min(by: { abs(labels[$0].center.x + frame.minX - p.x) < abs(labels[$1].center.x + frame.minX - p.x) }), near != chosen else { return }
        chosen = near
        mark()
    }

    private func mark() {
        for (n, l) in labels.enumerated() {
            l.backgroundColor = n == chosen ? Look.redFill : .clear
            l.textColor = n == chosen ? .white : .label
        }
    }
}
