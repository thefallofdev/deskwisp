import AppKit

// Draws the app icon at every size macOS asks for: white mark, black tile, on
// Apple's 1024-point grid so macOS uses it as it is.
let folder = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
func icon(_ pixels: Int) -> Data {
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8, samplesPerPixel: 4,
                                  hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    let context = NSGraphicsContext(bitmapImageRep: bitmap)!.cgContext
    let scale = CGFloat(pixels) / 1024
    let tile = CGRect(x: 100, y: 100, width: 824, height: 824).applying(.init(scaleX: scale, y: scale))
    let shape = CGPath(roundedRect: tile, cornerWidth: 185.4 * scale, cornerHeight: 185.4 * scale, transform: nil)
    context.addPath(shape); context.setFillColor(CGColor(gray: 0, alpha: 1)); context.fillPath()
    // A hairline keeps the tile visible on dark backgrounds.
    let width = max(1, 8 * scale)
    context.addPath(CGPath(roundedRect: tile.insetBy(dx: width / 2, dy: width / 2), cornerWidth: 185.4 * scale - width / 2, cornerHeight: 185.4 * scale - width / 2, transform: nil))
    context.setStrokeColor(CGColor(gray: 1, alpha: 0.2)); context.setLineWidth(width); context.strokePath()
    let mark = tile.insetBy(dx: tile.width * 0.235, dy: tile.height * 0.235).offsetBy(dx: -4 * scale, dy: 0)
    WispMark.draw(in: context, rect: mark, color: CGColor(gray: 1, alpha: 1), dots: pixels >= 64)
    return bitmap.representation(using: .png, properties: [:])!
}
for (points, scales) in [(16, [1, 2]), (32, [1, 2]), (128, [1, 2]), (256, [1, 2]), (512, [1, 2])] {
    for scale in scales {
        let name = "icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"
        try icon(points * scale).write(to: folder.appendingPathComponent(name))
    }
}
