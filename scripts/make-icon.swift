// Draws the app icon into Resources/TinyFlow.icns. Only needed after changing the drawing:  swift scripts/make-icon.swift
import AppKit

func color(_ red: CGFloat, _ green: CGFloat, _ blue: CGFloat, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: red, green: green, blue: blue, alpha: alpha)
}
let space = CGColorSpace(name: CGColorSpace.sRGB)!
let neon = CGGradient(colorsSpace: space, colors: [color(0.24, 0.56, 1), color(0.62, 0.42, 1), color(1, 0.40, 0.62)] as CFArray, locations: nil)!
let night = CGGradient(colorsSpace: space, colors: [color(0.15, 0.14, 0.24), color(0.04, 0.04, 0.07)] as CFArray, locations: nil)!

func icon(_ pixels: Int) -> Data {
    let context = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let scale = CGFloat(pixels) / 1024
    context.scaleBy(x: scale, y: scale)
    // Apple's grid: 824 points of 1024, with room for the shadow.
    let plate = CGPath(roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824), cornerWidth: 186, cornerHeight: 186, transform: nil)
    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: -10 * scale), blur: 24 * scale, color: color(0, 0, 0, 0.4))
    context.addPath(plate); context.setFillColor(color(0.04, 0.04, 0.07)); context.fillPath()
    context.restoreGState()
    context.saveGState()
    context.addPath(plate); context.clip()
    context.drawLinearGradient(night, start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 100), options: [])
    context.restoreGState()

    // Five bars, thick enough to read in a menu.
    let bars = CGMutablePath()
    for (index, height) in [170, 370, 540, 300, 150].enumerated() {
        bars.addRoundedRect(in: CGRect(x: 512 + CGFloat(index - 2) * 122 - 37, y: 512 - CGFloat(height) / 2, width: 74, height: CGFloat(height)),
                            cornerWidth: 37, cornerHeight: 37)
    }
    context.saveGState()
    context.setShadow(offset: .zero, blur: 70 * scale, color: color(0.62, 0.42, 1, 0.75))
    context.addPath(bars); context.setFillColor(color(0.62, 0.42, 1)); context.fillPath()
    context.restoreGState()
    context.addPath(bars); context.clip()
    context.drawLinearGradient(neon, start: CGPoint(x: 231, y: 512), end: CGPoint(x: 793, y: 512), options: [])
    return NSBitmapImageRep(cgImage: context.makeImage()!).representation(using: .png, properties: [:])!
}

let set = FileManager.default.temporaryDirectory.appendingPathComponent("TinyFlow-\(UUID()).iconset")
try FileManager.default.createDirectory(at: set, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(at: set) }
for size in [16, 32, 128, 256, 512] {
    try icon(size).write(to: set.appendingPathComponent("icon_\(size)x\(size).png"))
    try icon(size * 2).write(to: set.appendingPathComponent("icon_\(size)x\(size)@2x.png"))
}
let pack = try Process.run(URL(fileURLWithPath: "/usr/bin/iconutil"), arguments: ["-c", "icns", set.path, "-o", "Resources/TinyFlow.icns"])
pack.waitUntilExit()
exit(pack.terminationStatus)
