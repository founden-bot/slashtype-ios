import UIKit

/// The keys for typing: letters in the person's own arrangement, numbers and signs, and a "/" of its own, since that is
/// how a keyword starts.
final class LettersView: UIView {
    enum Page { case letters, symbols, more }
    enum Shift { case off, once, locked }

    var onKey: (Key) -> Void = { _ in }
    /// Set up by the controller: the globe key needs the controller's own handler.
    var globe: (KeyButton) -> Void = { _ in }
    var showsGlobe = true { didSet { if oldValue != showsGlobe { build() } } }
    var measures = Measures.fitting(width: 390, compactHeight: false, pad: false) { didSet { setNeedsLayout() } }
    private(set) var page = Page.letters
    var shift = Shift.once { didSet { if oldValue != shift { showCase() } } }
    var returnTitle: String? { didSet { if oldValue != returnTitle { showReturn() } } }

    private var rows: [[KeyButton]] = []
    private let balloon = UILabel()
    let deleting = Repeater()

    private static let arrangement: [String] = {
        let language = Locale.preferredLanguages.first?.prefix(2) ?? "en"
        switch language {
        case "de", "cs", "hu", "sk", "sl", "hr": return ["qwertzuiop", "asdfghjkl", "yxcvbnm"]
        case "fr": return ["azertyuiop", "qsdfghjklm", "wxcvbn"]
        default: return ["qwertyuiop", "asdfghjkl", "zxcvbnm"]
        }
    }()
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

    private func build() {
        deleting.stop()
        rows.flatMap { $0 }.forEach { $0.removeFromSuperview() }
        let source = page == .letters ? Self.arrangement : page == .symbols ? Self.symbolRows : Self.moreRows
        var made = source.map { $0.map { button(.character(String($0))) } }
        made[2].insert(button(page == .letters ? .shift : page == .symbols ? .moreSymbols : .symbols), at: 0)
        made[2].append(button(.delete))
        var bottom = [button(page == .letters ? .symbols : .letters)]
        if showsGlobe { let g = button(.globe); globe(g); bottom.append(g) }
        bottom += [button(.character("/")), button(.space), button(.enter)]
        made.append(bottom)
        rows = made
        rows.flatMap { $0 }.forEach(addSubview)
        balloon.removeFromSuperview()
        addSubview(balloon)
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
        case .letters: b.fill = Look.special; b.show(text: "ABC", size: 16); b.accessibilityLabel = String(localized: "letters"); b.accessibilityIdentifier = "key-abc"
        case .snippets: break
        case .globe: b.fill = Look.special; b.show(symbol: "globe"); b.accessibilityLabel = String(localized: "Next keyboard"); b.accessibilityIdentifier = "key-globe"
        case .space: b.show(text: String(localized: "space"), size: 16); b.accessibilityLabel = String(localized: "space"); b.accessibilityIdentifier = "key-space"
        case .enter: b.fill = Look.special; b.show(symbol: "return"); b.accessibilityIdentifier = "key-return"
        }
        guard key != .globe else { return b }
        b.addTarget(self, action: #selector(down(_:)), for: .touchDown)
        b.addTarget(self, action: #selector(up(_:)), for: [.touchUpInside, .touchUpOutside, .touchCancel, .touchDragExit])
        if key == .shift { b.addTarget(self, action: #selector(lock), for: .touchDownRepeat) }
        return b
    }

    private func showCase() {
        for case let b in rows.flatMap({ $0 }) {
            if case .character(let c) = b.key, page == .letters, c != "/" { b.show(text: shift == .off ? c : c.uppercased(), size: shift == .off ? 25 : 23) }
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
    func output(_ c: String) -> String { page == .letters && shift != .off ? c.uppercased() : c }

    @objc private func down(_ b: KeyButton) {
        UIDevice.current.playInputClick()
        if case .character(let c) = b.key { raise(b, output(c)) }
        if b.key == .delete { deleting.start { [weak self] in self?.onKey(.delete) } }
        onKey(b.key)
    }

    @objc private func up(_ b: KeyButton) {
        if b.key == .delete { deleting.stop() }
        balloon.isHidden = true
    }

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
        let unit = width / 10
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
                let edge = unit * 1.4, inner = row.dropFirst().dropLast()
                let w = page == .letters ? min(unit, (width - edge * 2) / CGFloat(inner.count)) : (width - edge * 2) / CGFloat(inner.count)
                place(row[0], left, edge)
                place(row[row.count - 1], left + width - edge, edge)
                let start = left + (width - w * CGFloat(inner.count)) / 2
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
