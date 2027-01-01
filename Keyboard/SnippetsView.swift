import UIKit

/// Every snippet as a tile: a tap types it. Below them the few keys a person needs around a snippet.
final class SnippetsView: UIView, UICollectionViewDataSource, UICollectionViewDelegate {
    var rowHeight: CGFloat { CardLayout(traitCollection, measures).height }
    var onPick: (Snippet) -> Void = { _ in }
    var onKey: (Key) -> Void = { _ in }
    var globe: (KeyButton) -> Void = { _ in } { didSet { build() } }
    var showsGlobe = true { didSet { if oldValue != showsGlobe { build() } } }
    var measures = Measures.fitting(width: 390, compactHeight: false, pad: false) { didSet {
        if oldValue.row != measures.row || oldValue.side != measures.side {
            grid.collectionViewLayout.invalidateLayout()
            grid.reloadData()
        }
        setNeedsLayout()
    } }
    var snippets: [Snippet] = [] {
        didSet {
            empty.isHidden = !snippets.isEmpty
            if oldValue != snippets {
                closePreview()
                grid.reloadData()
                grid.contentOffset = .zero
            }
        }
    }
    var message = "" { didSet { empty.text = message } }
    /// Above the letters it is only the tiles.
    var hidesKeys = false { didSet { if oldValue != hidesKeys { keys.forEach { $0.isHidden = hidesKeys }; setNeedsLayout() } } }
    let deleting = Repeater()

    private var keys: [KeyButton] = []
    private let empty = UILabel()
    private var reader: ReplyPreview?
    private lazy var grid = UICollectionView(frame: .zero, collectionViewLayout: UICollectionViewCompositionalLayout { [weak self] _, environment in
        let width = environment.container.effectiveContentSize.width
        guard let self else { return nil }
        let layout = CardLayout(environment.traitCollection, self.measures)
        let side = self.measures.side
        let columns = layout.columns(in: width - 2 * side)
        let item = NSCollectionLayoutItem(layoutSize: .init(widthDimension: .fractionalWidth(1 / CGFloat(columns)), heightDimension: .fractionalHeight(1)))
        item.contentInsets = .init(top: 3, leading: 3, bottom: 3, trailing: 3)
        let row = NSCollectionLayoutGroup.horizontal(layoutSize: .init(widthDimension: .fractionalWidth(1), heightDimension: .absolute(layout.height)), repeatingSubitem: item, count: columns)
        let section = NSCollectionLayoutSection(group: row)
        section.contentInsets = .init(top: 0, leading: side, bottom: 0, trailing: side)
        return section
    })

    override init(frame: CGRect) {
        super.init(frame: frame)
        grid.backgroundColor = .clear
        grid.dataSource = self
        grid.delegate = self
        grid.delaysContentTouches = false
        grid.register(Tile.self, forCellWithReuseIdentifier: "tile")
        // The recognizer cancels the normal tap when a hold begins. Releasing it must never
        // insert the reply, particularly one configured to press Return.
        grid.addGestureRecognizer(UILongPressGestureRecognizer(target: self, action: #selector(held(_:))))
        registerForTraitChanges([UITraitPreferredContentSizeCategory.self, UITraitLegibilityWeight.self]) {
            (view: SnippetsView, _: UITraitCollection) in
            view.grid.collectionViewLayout.invalidateLayout()
            view.grid.reloadData()
        }
        empty.numberOfLines = 0
        empty.textAlignment = .center
        empty.font = .preferredFont(forTextStyle: .subheadline)
        empty.textColor = .secondaryLabel
        addSubview(grid); addSubview(empty)
        build()
    }

    required init?(coder: NSCoder) { nil }

    private func build() {
        keys.forEach { $0.removeFromSuperview() }
        var wanted: [Key] = [.letters]
        if showsGlobe { wanted.append(.globe) }
        wanted += [.space, .delete, .enter]
        keys = wanted.map { key in
            let b = KeyButton(key)
            b.fill = key == .space ? Look.key : Look.special
            switch key {
            case .letters: b.show(text: Alphabet.mine[0].sign, size: 16); b.accessibilityLabel = String(localized: "letters"); b.accessibilityIdentifier = "key-abc"
            case .globe: b.show(symbol: "globe"); b.accessibilityLabel = String(localized: "Next keyboard"); b.accessibilityIdentifier = "key-globe"; globe(b)
            case .space: b.show(text: String(localized: "space"), size: 16); b.accessibilityIdentifier = "key-space"
            case .delete: b.show(symbol: "delete.left"); b.accessibilityLabel = String(localized: "delete"); b.accessibilityIdentifier = "key-delete"
            default: b.show(symbol: "return"); b.accessibilityLabel = String(localized: "return"); b.accessibilityIdentifier = "key-return"
            }
            if key != .globe {
                b.addAction(UIAction { [weak self] _ in
                    UIDevice.current.playInputClick()
                    self?.closePreview()
                    self?.onKey(key)
                    if key == .delete { self?.deleting.start { self?.onKey(.delete) } }
                }, for: .touchDown)
                if key == .delete { b.addAction(UIAction { [weak self] _ in self?.deleting.stop() }, for: [.touchUpInside, .touchUpOutside, .touchCancel, .touchDragExit]) }
            }
            b.isHidden = hidesKeys
            addSubview(b)
            return b
        }
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let m = measures, keysTop = bounds.height - m.row - 4
        grid.frame = CGRect(x: 0, y: 0, width: bounds.width, height: max(0, hidesKeys ? bounds.height : keysTop))
        reader?.frame = grid.frame.insetBy(dx: 6, dy: 3)
        empty.frame = grid.frame.insetBy(dx: 28, dy: 4)
        let width = bounds.width - m.side * 2, unit = width / 10, small = unit * 1.4
        var x = m.side
        for b in keys {
            let w = b.key == .space ? width - small * CGFloat(keys.count - 2) - unit * 2.2 : b.key == .enter ? unit * 2.2 : small
            b.frame = CGRect(x: x, y: keysTop, width: w, height: m.row)
            b.inset = UIEdgeInsets(top: m.gapY / 2, left: m.gapX / 2, bottom: m.gapY / 2, right: m.gapX / 2)
            x += w
        }
    }

    func collectionView(_ view: UICollectionView, numberOfItemsInSection section: Int) -> Int { snippets.count }

    func collectionView(_ view: UICollectionView, cellForItemAt path: IndexPath) -> UICollectionViewCell {
        let tile = view.dequeueReusableCell(withReuseIdentifier: "tile", for: path) as! Tile
        let reply = snippets[path.item]
        tile.show(reply, layout: CardLayout(traitCollection, measures)) { [weak self] in self?.openPreview(reply) }
        return tile
    }

    func collectionView(_ view: UICollectionView, didSelectItemAt path: IndexPath) {
        view.deselectItem(at: path, animated: true)
        guard reader == nil, snippets.indices.contains(path.item) else { return }
        UIDevice.current.playInputClick()
        onPick(snippets[path.item])
    }

    @objc private func held(_ gesture: UILongPressGestureRecognizer) {
        guard gesture.state == .began, let path = grid.indexPathForItem(at: gesture.location(in: grid)),
              snippets.indices.contains(path.item) else { return }
        openPreview(snippets[path.item])
    }

    private func openPreview(_ reply: Snippet) {
        guard reader == nil else { return }
        let preview = ReplyPreview(reply) { [weak self] in self?.closePreview() }
        reader = preview
        grid.isHidden = true
        addSubview(preview)
        setNeedsLayout()
        UIAccessibility.post(notification: .layoutChanged, argument: preview.body)
    }

    func closePreview() {
        guard let reader else { return }
        reader.removeFromSuperview()
        self.reader = nil
        grid.isHidden = false
        UIAccessibility.post(notification: .layoutChanged, argument: grid)
    }
}

/// Size the grid from the same fonts the tiles use. Make room by wrapping into fewer
/// columns and scrolling inside the keyboard, never by growing the keyboard itself.
private struct CardLayout {
    let title: UIFont, body: UIFont, keyword: UIFont
    let lines: Int

    init(_ traits: UITraitCollection, _ measures: Measures) {
        let heading = UIFont.preferredFont(forTextStyle: .headline, compatibleWith: traits)
        let text = UIFont.preferredFont(forTextStyle: .body, compatibleWith: traits)
        let size = UIFont.preferredFont(forTextStyle: .subheadline, compatibleWith: traits).pointSize
        // In landscape at the very largest sizes, even a heading and one line can
        // exceed the three key rows available. Fit only the card. The scrollable
        // reader always uses the full preferred size.
        let space = 3 * measures.row - Self.padding
        lines = ceil(heading.lineHeight) + 2 * ceil(text.lineHeight) <= space ? 2 : 1
        let ratio = min(1, floor(space / CGFloat(lines + 1)) / max(heading.lineHeight, text.lineHeight))
        title = heading.withSize(floor(heading.pointSize * ratio))
        body = text.withSize(floor(text.pointSize * ratio))
        keyword = .monospacedSystemFont(ofSize: floor(size * ratio), weight: .medium)
    }

    // Vertical padding, gap between lines and gutters between tiles.
    private static let padding: CGFloat = 18
    var height: CGFloat {
        max(81, ceil(max(title.lineHeight, keyword.lineHeight)) + CGFloat(lines) * ceil(body.lineHeight) + Self.padding)
    }

    func columns(in width: CGFloat) -> Int {
        max(1, Int(width / max(176, body.pointSize * 10.5)))
    }
}

private final class Tile: UICollectionViewCell {
    private let title = UILabel(), keyword = UILabel(), preview = UILabel()
    private let sends = UIImageView(image: UIImage(systemName: "return"))

    override init(frame: CGRect) {
        super.init(frame: frame)
        contentView.layer.cornerRadius = 10
        contentView.layer.cornerCurve = .continuous
        contentView.clipsToBounds = true
        keyword.textColor = .secondaryLabel
        keyword.lineBreakMode = .byTruncatingMiddle
        keyword.setContentHuggingPriority(.required, for: .horizontal)
        keyword.setContentCompressionResistancePriority(.defaultHigh + 1, for: .horizontal)
        sends.tintColor = .label
        sends.setContentCompressionResistancePriority(.required, for: .horizontal)
        sends.setContentHuggingPriority(.required, for: .horizontal)
        let top = UIStackView(arrangedSubviews: [title, keyword, sends])
        top.spacing = 6
        top.alignment = .center
        let all = UIStackView(arrangedSubviews: [top, preview])
        all.axis = .vertical
        all.spacing = 2
        all.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(all)
        NSLayoutConstraint.activate([
            all.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 10),
            all.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -10),
            all.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 5),
            keyword.widthAnchor.constraint(lessThanOrEqualTo: top.widthAnchor, multiplier: 0.42),
        ])
        contentView.backgroundColor = Look.key
        isAccessibilityElement = true
        accessibilityTraits = .button
    }

    required init?(coder: NSCoder) { nil }

    func show(_ s: Snippet, layout: CardLayout, read: @escaping () -> Void) {
        title.font = layout.title
        keyword.font = layout.keyword
        preview.font = layout.body
        preview.numberOfLines = layout.lines
        sends.preferredSymbolConfiguration = .init(font: layout.keyword)
        // Without a name, leave the first words for the preview instead of showing them twice.
        title.text = s.name.isEmpty ? s.keyword : s.name
        keyword.isHidden = s.name.isEmpty
        keyword.text = s.keyword
        preview.text = s.text.contains("{date") || s.text.contains("{time") ? Placeholders.fill(s.text, clipboard: "").text.replacingOccurrences(of: "\n", with: " ") : s.preview
        sends.isHidden = s.enter != true || !BlankFill.uniqueBlanks(in: s.text).isEmpty
        accessibilityLabel = [s.name, s.keyword, preview.text ?? "", sends.isHidden ? "" : String(localized: "return")]
            .filter { !$0.isEmpty }.joined(separator: ", ")
        accessibilityCustomActions = [UIAccessibilityCustomAction(name: String(localized: "Preview")) { _ in read(); return true }]
        accessibilityIdentifier = "tile-" + s.keyword
    }

    override var isHighlighted: Bool { didSet { contentView.backgroundColor = isHighlighted ? Look.pressed : Look.key } }
}

/// Read the whole saved template, including line breaks and unfilled fields. No text
/// document proxy, no clipboard and no insertion action, even for an automatic Return.
private final class ReplyPreview: UIView {
    let body = UITextView()
    private let dismiss: () -> Void

    init(_ reply: Snippet, dismiss: @escaping () -> Void) {
        self.dismiss = dismiss
        super.init(frame: .zero)
        backgroundColor = .secondarySystemGroupedBackground
        layer.cornerRadius = 10
        clipsToBounds = true
        accessibilityViewIsModal = true
        body.backgroundColor = .clear
        body.isEditable = false
        body.isSelectable = false
        body.font = .preferredFont(forTextStyle: .title2)
        body.adjustsFontForContentSizeCategory = true
        body.textColor = .label
        body.text = reply.text
        body.accessibilityIdentifier = "reply-preview"
        body.textContainerInset = .init(top: 8, left: 7, bottom: 8, right: 7)
        let close = UIButton(type: .close, primaryAction: UIAction { _ in dismiss() })
        close.accessibilityLabel = String(localized: "Close")
        close.accessibilityIdentifier = "close-preview"
        for view in [body, close] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        NSLayoutConstraint.activate([
            close.trailingAnchor.constraint(equalTo: trailingAnchor),
            close.topAnchor.constraint(equalTo: topAnchor),
            close.widthAnchor.constraint(equalToConstant: 44),
            close.heightAnchor.constraint(equalToConstant: 44),
            body.topAnchor.constraint(equalTo: topAnchor),
            body.bottomAnchor.constraint(equalTo: bottomAnchor),
            body.leadingAnchor.constraint(equalTo: leadingAnchor),
            body.trailingAnchor.constraint(equalTo: close.leadingAnchor),
        ])
    }

    required init?(coder: NSCoder) { nil }
    override func accessibilityPerformEscape() -> Bool { dismiss(); return true }
}
