// Draws the app icon and writes it, in every size macOS wants, into an .appiconset.
//
//     swift Scripts/make-icon.swift Fractions/Assets.xcassets/AppIcon.appiconset
import AppKit

let folder = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : ".")

/// The icon at `pixels` × `pixels`: a display divided into five columns, one of them taken.
func icon(_ pixels: Int) -> Data {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8, samplesPerPixel: 4,
        hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    // Everything below is laid out on the 1024-point grid of a macOS icon.
    let scale = CGFloat(pixels) / 1024
    let transform = NSAffineTransform()
    transform.scale(by: scale)
    transform.concat()

    let tile = NSRect(x: 100, y: 100, width: 824, height: 824)
    let shape = NSBezierPath(roundedRect: tile, xRadius: 185, yRadius: 185)

    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.3)
    shadow.shadowOffset = NSSize(width: 0, height: -10 * scale)
    shadow.shadowBlurRadius = 22 * scale
    shadow.set()
    NSColor.black.setFill()
    shape.fill()
    NSGraphicsContext.restoreGraphicsState()

    NSGradient(
        starting: NSColor(srgbRed: 0.33, green: 0.47, blue: 0.98, alpha: 1),
        ending: NSColor(srgbRed: 0.16, green: 0.21, blue: 0.62, alpha: 1))!
        .draw(in: shape, angle: -90)

    let columns = 5, taken = 1
    let area = NSRect(x: 196, y: 312, width: 632, height: 400)
    let gap: CGFloat = 20
    let width = (area.width - gap * CGFloat(columns - 1)) / CGFloat(columns)
    for column in 0..<columns {
        let bar = NSRect(x: area.minX + CGFloat(column) * (width + gap), y: area.minY, width: width, height: area.height)
        NSColor.white.withAlphaComponent(column == taken ? 1 : 0.28).setFill()
        NSBezierPath(roundedRect: bar, xRadius: 24, yRadius: 24).fill()
    }
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

var images: [[String: String]] = []
for points in [16, 32, 128, 256, 512] {
    for factor in [1, 2] {
        let name = "icon_\(points)x\(points)\(factor == 2 ? "@2x" : "").png"
        try icon(points * factor).write(to: folder.appendingPathComponent(name))
        images.append(["idiom": "mac", "size": "\(points)x\(points)", "scale": "\(factor)x", "filename": name])
    }
}
let contents: [String: Any] = ["images": images, "info": ["author": "xcode", "version": 1]]
try JSONSerialization.data(withJSONObject: contents, options: [.prettyPrinted, .sortedKeys])
    .write(to: folder.appendingPathComponent("Contents.json"))
print("Wrote \(images.count) images to \(folder.path)")
