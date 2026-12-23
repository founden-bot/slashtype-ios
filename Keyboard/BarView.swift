import UIKit

/// The strip above the keys: a search field over the tiles; while typing, the snippets that fit what is being typed.
final class BarView: UIView {
    enum Content: Equatable {
        case browse
        case search(String)
        case typing
    }

    var onPick: (Snippet) -> Void = { _ in }
    var onSearch: () -> Void = {}
    var onClose: () -> Void = {}
    /// The matches stand as tiles below, so the search field takes the whole strip.
    var wide = false { didSet { if oldValue != wide { setNeedsLayout() } } }

    private let field = UIButton(type: .system)
    private let close = UIButton(type: .system)
    private let chips = UIScrollView()
    private let row = UIStackView()
    private var shown: [Snippet] = []
    private var content = Content.browse
    /// New chips: their first one comes into view.
    private var starts = false

    override init(frame: CGRect) {
        super.init(frame: frame)
        field.addAction(UIAction { [weak self] _ in self?.onSearch() }, for: .touchUpInside)
        field.accessibilityIdentifier = "bar-search"
        close.addAction(UIAction { [weak self] _ in self?.onClose() }, for: .touchUpInside)
        close.tintColor = .secondaryLabel
        chips.showsHorizontalScrollIndicator = false
        chips.delaysContentTouches = false
        row.spacing = 6
        row.alignment = .center
        chips.addSubview(row)
        [chips, field, close].forEach(addSubview)
        show(.browse, offers: [])
    }

    required init?(coder: NSCoder) { nil }

    func show(_ content: Content, offers: [Snippet]) {
        self.content = content
        var look = UIButton.Configuration.filled()
        look.baseBackgroundColor = Look.key
        look.cornerStyle = .capsule
        look.image = UIImage(systemName: "magnifyingglass")
        look.preferredSymbolConfigurationForImage = .init(pointSize: 13, weight: .medium)
        look.imagePadding = 6
        look.contentInsets = .init(top: 0, leading: 12, bottom: 0, trailing: 12)
        look.titleLineBreakMode = .byTruncatingHead
        var title = AttributedString()
        switch content {
        case .browse:
            title = AttributedString(String(localized: "Search your snippets"))
            look.baseForegroundColor = .secondaryLabel
        case .search(let query):
            title = AttributedString(query.isEmpty ? String(localized: "Type to search") : query)
            look.baseForegroundColor = query.isEmpty ? .secondaryLabel : .label
        case .typing: break
        }
        title.font = .systemFont(ofSize: 15)
        look.attributedTitle = title
        field.configuration = look
        field.contentHorizontalAlignment = .leading
        field.isHidden = content == .typing
        close.isHidden = content == .browse
        close.setImage(UIImage(systemName: content == .typing ? "square.grid.2x2" : "xmark.circle.fill"), for: .normal)
        close.accessibilityLabel = content == .typing ? String(localized: "Show all snippets") : String(localized: "Close search")
        close.accessibilityIdentifier = content == .typing ? "bar-grid" : "bar-close"
        chips.isHidden = content == .browse
        if offers != shown {
            shown = offers
            row.arrangedSubviews.forEach { $0.removeFromSuperview() }
            for s in offers { row.addArrangedSubview(chip(s)) }
            starts = true
        }
        setNeedsLayout()
    }

    private func chip(_ s: Snippet) -> UIButton {
        var look = UIButton.Configuration.filled()
        look.baseBackgroundColor = Look.key
        look.baseForegroundColor = .label
        look.cornerStyle = .capsule
        look.contentInsets = .init(top: 7, leading: 12, bottom: 7, trailing: 12)
        var title = AttributedString(String(s.title.prefix(24)))
        title.font = .systemFont(ofSize: 15, weight: .medium)
        look.attributedTitle = title
        let b = UIButton(configuration: look, primaryAction: UIAction { [weak self] _ in self?.onPick(s) })
        b.accessibilityIdentifier = "chip-" + s.keyword
        b.accessibilityHint = s.preview
        return b
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let h = min(bounds.height - 12, 38), y = (bounds.height - h) / 2, w = bounds.width
        switch content {
        case .browse:
            field.frame = CGRect(x: 6, y: y, width: w - 12, height: h)
        case .search:
            field.frame = CGRect(x: 6, y: y, width: wide ? w - 50 : min(150, w * 0.4), height: h)
            close.frame = CGRect(x: field.frame.maxX, y: y, width: 38, height: h)
            chips.frame = CGRect(x: close.frame.maxX, y: 0, width: w - close.frame.maxX, height: bounds.height)
        case .typing:
            close.frame = CGRect(x: 4, y: y, width: 44, height: h)
            chips.frame = CGRect(x: close.frame.maxX, y: 0, width: w - close.frame.maxX, height: bounds.height)
        }
        // Arabic and Hebrew: the strip runs from the right.
        let mirrored = effectiveUserInterfaceLayoutDirection == .rightToLeft
        if mirrored { for part in [field, close, chips] { part.frame.origin.x = w - part.frame.maxX } }
        let size = row.systemLayoutSizeFitting(UIView.layoutFittingCompressedSize)
        let all = mirrored ? max(size.width + 8, chips.bounds.width) : size.width + 8
        row.frame = CGRect(x: mirrored ? all - size.width : 0, y: (bounds.height - size.height) / 2, width: size.width, height: size.height)
        chips.contentSize = CGSize(width: all, height: bounds.height)
        if starts { starts = false; chips.contentOffset.x = mirrored ? all - chips.bounds.width : 0 }
    }
}
