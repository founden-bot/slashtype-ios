// App Store pictures: each raw simulator capture set on the brand red with a headline above it, at the capture's own
// size (6.9" iPhone, 13" iPad). Usage: frame-pictures <raw dir> <out dir> [language]   (iphone-store-01.png -> iphone-01.png)
import CoreGraphics
import CoreText
import Foundation
import ImageIO
import UniformTypeIdentifiers

let words: [String: [String]] = [
    "en": ["One tap types\nthe whole text", "Or type its /keyword\nin any app", "Everything you type\nagain and again", "Save it once,\nuse it everywhere", "Never asks for\nFull Access"],
    "de": ["Ein Tipp schreibt\nden ganzen Text", "Oder tippe das Kürzel\nin jeder App", "Alles, was du immer\nwieder schreibst", "Einmal speichern,\nüberall nutzen", "Fragt nie nach\nvollem Zugriff"],
    "fr": ["Une touche écrit\ntout le texte", "Ou tapez son mot-clé\ndans vos apps", "Tout ce que vous\nécrivez sans cesse", "Enregistrez une fois,\nutilisez partout", "Ne demande jamais\nl’accès complet"],
    "es": ["Un toque escribe\ntodo el texto", "O escribe su\npalabra clave", "Todo lo que escribes\nuna y otra vez", "Guárdalo una vez,\núsalo en todas partes", "Nunca pide\nacceso total"],
    "it": ["Un tocco scrive\ntutto il testo", "O scrivi la sua parola\nchiave in ogni app", "Tutto ciò che scrivi\nogni giorno", "Salvalo una volta,\nusalo ovunque", "Non chiede mai\nl’accesso completo"],
    "pt-BR": ["Um toque escreve\no texto inteiro", "Ou digite a\npalavra-chave", "Tudo o que você\nescreve sempre", "Salve uma vez,\nuse em todo lugar", "Nunca pede\nacesso total"],
    "nl": ["Eén tik typt\nde hele tekst", "Of typ het trefwoord\nin elke app", "Alles wat je steeds\nopnieuw typt", "Eén keer bewaren,\noveral gebruiken", "Vraagt nooit om\nvolledige toegang"],
]
let language = CommandLine.arguments.count > 3 ? CommandLine.arguments[3] : "en"
let captions = Dictionary(uniqueKeysWithValues: words[language]!.enumerated().map { ("store-0\($0.offset + 1)", $0.element) })
let space = CGColorSpace(name: CGColorSpace.sRGB)!
let red = CGColor(srgbRed: 0xD4 / 255, green: 0x36 / 255, blue: 0x1C / 255, alpha: 1), white = CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1)
let raw = URL(fileURLWithPath: CommandLine.arguments[1]), out = URL(fileURLWithPath: CommandLine.arguments[2])
try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
for name in try FileManager.default.contentsOfDirectory(atPath: raw.path).sorted() where name.hasSuffix(".png") {
    guard let caption = captions.first(where: { name.contains($0.key) }),
          let source = CGImageSourceCreateWithURL(raw.appendingPathComponent(name) as CFURL, nil), let shot = CGImageSourceCreateImageAtIndex(source, 0, nil) else { continue }
    let W = CGFloat(shot.width), H = CGFloat(shot.height)
    let ctx = CGContext(data: nil, width: shot.width, height: shot.height, bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    ctx.setFillColor(red)
    ctx.fill(CGRect(x: 0, y: 0, width: W, height: H))
    let size = W * 0.083
    var align = CTTextAlignment.center, lines: CGFloat = 1.02
    let para = CTParagraphStyleCreate([CTParagraphStyleSetting(spec: .alignment, valueSize: MemoryLayout<CTTextAlignment>.size, value: &align),
                                       CTParagraphStyleSetting(spec: .lineHeightMultiple, valueSize: MemoryLayout<CGFloat>.size, value: &lines)], 2)
    let text = NSAttributedString(string: caption.value, attributes: [
        NSAttributedString.Key(kCTFontAttributeName as String): CTFontCreateUIFontForLanguage(.emphasizedSystem, size, nil)!,
        NSAttributedString.Key(kCTForegroundColorAttributeName as String): white, NSAttributedString.Key(kCTParagraphStyleAttributeName as String): para])
    let top = size * 4.1
    let frame = CTFramesetterCreateFrame(CTFramesetterCreateWithAttributedString(text), CFRange(location: 0, length: 0),
        CGPath(rect: CGRect(x: 40, y: H - top + size * 0.35, width: W - 80, height: top - size * 1.15), transform: nil), nil)
    CTFrameDraw(frame, ctx)
    // The whole screen fits under the headline, so the keyboard at its foot is in the picture.
    let h = H - top - H * 0.025, w = h * W / H, box = CGRect(x: (W - w) / 2, y: H * 0.025, width: w, height: h), r = w * 0.075
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -14), blur: 70, color: CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.35))
    ctx.addPath(CGPath(roundedRect: box, cornerWidth: r, cornerHeight: r, transform: nil)); ctx.setFillColor(white); ctx.fillPath()
    ctx.restoreGState()
    ctx.saveGState()
    ctx.addPath(CGPath(roundedRect: box, cornerWidth: r, cornerHeight: r, transform: nil)); ctx.clip()
    ctx.interpolationQuality = .high
    ctx.draw(shot, in: box)
    ctx.restoreGState()
    let file = name.replacingOccurrences(of: "-store", with: "")
    let dest = CGImageDestinationCreateWithURL(out.appendingPathComponent(file) as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, ctx.makeImage()!, nil)
    precondition(CGImageDestinationFinalize(dest))
    print("framed", file)
}
