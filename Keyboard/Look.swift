import UIKit

/// The keyboard's colours and measures, close to the iPhone's own keyboard, with Slashtype's red for what is ours.
enum Look {
    static let red = UIColor { $0.userInterfaceStyle == .dark ? UIColor(red: 1, green: 0.42, blue: 0.32, alpha: 1) : UIColor(red: 0xD4 / 255, green: 0x36 / 255, blue: 0x1C / 255, alpha: 1) }
    static let redFill = UIColor(red: 0xD4 / 255, green: 0x36 / 255, blue: 0x1C / 255, alpha: 1)
    static let key = UIColor { $0.userInterfaceStyle == .dark ? UIColor(white: 1, alpha: 0.28) : .white }
    static let special = UIColor { $0.userInterfaceStyle == .dark ? UIColor(white: 1, alpha: 0.12) : UIColor(red: 0.67, green: 0.69, blue: 0.73, alpha: 0.75) }
    static let pressed = UIColor { $0.userInterfaceStyle == .dark ? UIColor(white: 1, alpha: 0.42) : UIColor(red: 0.80, green: 0.82, blue: 0.85, alpha: 1) }
    static let ink = UIColor.label
    static let shadow = UIColor { $0.userInterfaceStyle == .dark ? UIColor(white: 0, alpha: 0.4) : UIColor(red: 0.53, green: 0.54, blue: 0.56, alpha: 0.7) }
    static let corner: CGFloat = 8
}

struct Measures {
    let bar: CGFloat, row: CGFloat, gapX: CGFloat, gapY: CGFloat, side: CGFloat
    var height: CGFloat { bar + row * 4 + 4 }

    static func fitting(width: CGFloat, compactHeight: Bool, pad: Bool) -> Measures {
        if pad { return Measures(bar: 56, row: 62, gapX: 10, gapY: 10, side: 8) }
        if compactHeight { return Measures(bar: 40, row: 39, gapX: 6, gapY: 6, side: 60) }
        return Measures(bar: 50, row: 54, gapX: 6, gapY: 11, side: 3)
    }
}
