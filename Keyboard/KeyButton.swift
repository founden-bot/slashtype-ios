import UIKit

enum Key: Equatable {
    case character(String)
    case shift, delete, symbols, moreSymbols, letters, alphabet, snippets, globe, space, enter
}

/// One key. Its touch area is its whole frame, up to its neighbours; its cap is drawn inside that.
final class KeyButton: UIControl {
    let key: Key
    private let cap = UIView()
    private let label = UILabel()
    private let icon = UIImageView()
    var inset = UIEdgeInsets.zero { didSet { setNeedsLayout() } }
    var fill = Look.key { didSet { paint() } }
    var ink = Look.ink { didSet { label.textColor = ink; icon.tintColor = ink } }

    init(_ key: Key) {
        self.key = key
        super.init(frame: .zero)
        isMultipleTouchEnabled = false
        cap.isUserInteractionEnabled = false
        cap.layer.cornerRadius = Look.corner
        cap.layer.cornerCurve = .continuous
        cap.layer.shadowOffset = CGSize(width: 0, height: 1)
        cap.layer.shadowRadius = 0
        cap.layer.shadowOpacity = 1
        label.textAlignment = .center
        label.adjustsFontSizeToFitWidth = true
        label.minimumScaleFactor = 0.6
        icon.contentMode = .center
        icon.preferredSymbolConfiguration = .init(pointSize: 19, weight: .regular)
        addSubview(cap); cap.addSubview(label); cap.addSubview(icon)
        label.textColor = ink
        icon.tintColor = ink
        isAccessibilityElement = true
        accessibilityTraits = .keyboardKey
        paint()
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (button: KeyButton, _: UITraitCollection) in button.paint() }
    }

    required init?(coder: NSCoder) { nil }

    func show(text: String, size: CGFloat, weight: UIFont.Weight = .regular) {
        icon.image = nil
        label.text = text
        label.font = .systemFont(ofSize: size, weight: weight)
    }

    func show(symbol: String) {
        label.text = nil
        icon.image = UIImage(systemName: symbol)
    }

    private func paint() {
        cap.backgroundColor = isHighlighted ? Look.pressed : fill
        cap.layer.shadowColor = Look.shadow.resolvedColor(with: traitCollection).cgColor
    }

    override var isHighlighted: Bool { didSet { paint() } }

    /// Where the finger is while it holds this key, in the keyboard's own coordinates.
    var onMove: (CGPoint) -> Void = { _ in }
    override func continueTracking(_ touch: UITouch, with event: UIEvent?) -> Bool {
        onMove(touch.location(in: superview))
        return super.continueTracking(touch, with: event)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        cap.frame = bounds.inset(by: inset)
        cap.layer.shadowPath = UIBezierPath(roundedRect: cap.bounds, cornerRadius: Look.corner).cgPath
        label.frame = cap.bounds.insetBy(dx: 2, dy: 0)
        icon.frame = cap.bounds
    }

    /// Where the enlarged letter stands while the key is held.
    var capFrame: CGRect { cap.frame.offsetBy(dx: frame.minX, dy: frame.minY) }
}

/// A key held down: it acts again and again, faster than a finger could.
final class Repeater {
    private var timer: Timer?
    private var count = 0
    /// Held long enough to delete by the word.
    var isLong: Bool { count > 14 }

    func start(_ action: @escaping () -> Void) {
        stop()
        timer = Timer.scheduledTimer(withTimeInterval: 0.42, repeats: false) { [weak self] _ in
            self?.timer = Timer.scheduledTimer(withTimeInterval: 0.09, repeats: true) { [weak self] _ in
                self?.count += 1
                action()
            }
        }
    }

    func stop() { timer?.invalidate(); timer = nil; count = 0 }
}
