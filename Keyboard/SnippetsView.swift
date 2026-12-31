import UIKit

/// Every snippet as a tile: a tap types it. Below them the few keys a person needs around a snippet.
final class SnippetsView: UIView, UICollectionViewDataSource, UICollectionViewDelegate {
    static let row: CGFloat = 62
    var onPick: (Snippet) -> Void = { _ in }
    var onKey: (Key) -> Void = { _ in }
    var globe: (KeyButton) -> Void = { _ in } { didSet { build() } }
    var showsGlobe = true { didSet { if oldValue != showsGlobe { build() } } }
    var measures = Measures.fitting(width: 390, compactHeight: false, pad: false) { didSet { setNeedsLayout() } }
    var snippets: [Snippet] = [] { didSet { empty.isHidden = !snippets.isEmpty; if oldValue != snippets { grid.reloadData(); grid.contentOffset = .zero } } }
    var message = "" { didSet { empty.text = message } }
    /// Above the letters it is only the tiles.
    var hidesKeys = false { didSet { if oldValue != hidesKeys { keys.forEach { $0.isHidden = hidesKeys }; setNeedsLayout() } } }
    let deleting = Repeater()

    private var keys: [KeyButton] = []
    private let empty = UILabel()
    private lazy var grid = UICollectionView(frame: .zero, collectionViewLayout: UICollectionViewCompositionalLayout { [weak self] _, environment in
        let width = environment.container.effectiveContentSize.width
        let columns = max(2, Int(width / 210))
        let item = NSCollectionLayoutItem(layoutSize: .init(widthDimension: .fractionalWidth(1 / CGFloat(columns)), heightDimension: .fractionalHeight(1)))
        item.contentInsets = .init(top: 3, leading: 3, bottom: 3, trailing: 3)
        let row = NSCollectionLayoutGroup.horizontal(layoutSize: .init(widthDimension: .fractionalWidth(1), heightDimension: .absolute(Self.row)), repeatingSubitem: item, count: columns)
        let section = NSCollectionLayoutSection(group: row)
        section.contentInsets = .init(top: 0, leading: self?.measures.side ?? 3, bottom: 2, trailing: self?.measures.side ?? 3)
        return section
    })

    override init(frame: CGRect) {
        super.init(frame: frame)
        grid.backgroundColor = .clear
        grid.dataSource = self
        grid.delegate = self
        grid.delaysContentTouches = false
        grid.register(Tile.self, forCellWithReuseIdentifier: "tile")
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
        tile.show(snippets[path.item])
        return tile
    }

    func collectionView(_ view: UICollectionView, didSelectItemAt path: IndexPath) {
        view.deselectItem(at: path, animated: true)
        UIDevice.current.playInputClick()
        onPick(snippets[path.item])
    }
}

private final class Tile: UICollectionViewCell {
    private let title = UILabel(), keyword = UILabel(), preview = UILabel()
    /// Shown on a snippet that presses Return after itself.
    private let sends = UIImageView(image: UIImage(systemName: "return", withConfiguration: UIImage.SymbolConfiguration(pointSize: 11, weight: .semibold)))

    override init(frame: CGRect) {
        super.init(frame: frame)
        contentView.layer.cornerRadius = 10
        contentView.layer.cornerCurve = .continuous
        title.font = .systemFont(ofSize: 15, weight: .semibold)
        keyword.font = .monospacedSystemFont(ofSize: 11.5, weight: .semibold)
        keyword.textColor = Look.red
        keyword.setContentCompressionResistancePriority(.required, for: .horizontal)
        preview.font = .systemFont(ofSize: 13)
        preview.textColor = .secondaryLabel
        sends.tintColor = .secondaryLabel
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
            all.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
        ])
        contentView.backgroundColor = Look.key
        isAccessibilityElement = true
        accessibilityTraits = .button
    }

    required init?(coder: NSCoder) { nil }

    func show(_ s: Snippet) {
        title.text = s.title
        keyword.text = s.keyword.count <= 12 ? s.keyword : s.keyword.prefix(11) + "…"
        // Today's date as it will be typed, not its placeholder.
        preview.text = s.text.contains("{date") || s.text.contains("{time") ? Placeholders.fill(s.text, clipboard: "").text.replacingOccurrences(of: "\n", with: " ") : s.preview
        let hasBlanks = !BlankFill.uniqueBlanks(in: s.text).isEmpty
        sends.isHidden = s.enter != true || hasBlanks
        accessibilityLabel = "\(s.title), \(s.preview)" + (s.enter == true && !hasBlanks ? ", " + String(localized: "return") : "")
        accessibilityIdentifier = "tile-" + s.keyword
    }

    override var isHighlighted: Bool { didSet { contentView.backgroundColor = isHighlighted ? Look.pressed : Look.key } }
}
