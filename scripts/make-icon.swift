// Draws the App Store icon (1024 px, opaque, full bleed: iOS rounds the corners itself): Slashtype's mark, the slash,
// in white on the brand red. Usage: swift scripts/make-icon.swift <out.png>
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let size = 1024, s = CGFloat(size) / 128
let space = CGColorSpace(name: CGColorSpace.sRGB)!
let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
ctx.setFillColor(CGColor(srgbRed: 0xD4 / 255, green: 0x36 / 255, blue: 0x1C / 255, alpha: 1))
ctx.fill(CGRect(x: 0, y: 0, width: size, height: size))
ctx.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1))
let slash: [CGPoint] = [(71.5, 102), (88, 102), (56.5, 26), (40, 26)].map { CGPoint(x: $0.0 * s, y: $0.1 * s) }
ctx.addLines(between: slash)
ctx.closePath()
ctx.fillPath()
let dest = CGImageDestinationCreateWithURL(URL(fileURLWithPath: CommandLine.arguments[1]) as CFURL, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(dest, ctx.makeImage()!, nil)
precondition(CGImageDestinationFinalize(dest))
