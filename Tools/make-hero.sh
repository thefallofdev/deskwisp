#!/bin/zsh
# Composes the README picture from the exported Windows page and panel.
set -euo pipefail
cd "${0:A:h:h}"
script="$(mktemp -d)/hero.swift"
trap 'rm -rf "${script:h}"' EXIT
cat > "$script" <<'SWIFT'
import AppKit
let folder = "Design/Screenshots/"
let size = NSSize(width: 2400, height: 1440)
let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width), pixelsHigh: Int(size.height), bitsPerSample: 8,
                              samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
NSGraphicsContext.current!.imageInterpolation = .high
NSBezierPath(roundedRect: NSRect(origin: .zero, size: size), xRadius: 48, yRadius: 48).addClip()
NSGradient(starting: NSColor(white: 0.17, alpha: 1), ending: NSColor(white: 0.07, alpha: 1))!.draw(in: NSRect(origin: .zero, size: size), angle: -90)
func place(_ name: String, x: CGFloat, top: CGFloat, width: CGFloat, radius: CGFloat) {
    let image = NSImageRep(contentsOfFile: folder + name)!
    let height = width * CGFloat(image.pixelsHigh) / CGFloat(image.pixelsWide)
    let frame = NSRect(x: x, y: size.height - top - height, width: width, height: height)
    let shape = NSBezierPath(roundedRect: frame, xRadius: radius, yRadius: radius)
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = NSColor(white: 0, alpha: 0.6); shadow.shadowBlurRadius = 70; shadow.shadowOffset = NSSize(width: 0, height: -24)
    shadow.set(); NSColor.black.setFill(); shape.fill()
    NSGraphicsContext.restoreGraphicsState()
    NSGraphicsContext.saveGraphicsState()
    shape.addClip(); image.draw(in: frame)
    NSGraphicsContext.restoreGraphicsState()
    NSColor(white: 1, alpha: 0.16).setStroke(); shape.lineWidth = 2; shape.stroke()
}
place("deskwisp-01-windows@2x.png", x: 90, top: 120, width: 1560, radius: 30)
place("deskwisp-06-panel@2x.png", x: 1620, top: 230, width: 680, radius: 30)
try! bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: folder + "deskwisp-hero.png"))
SWIFT
xcrun swift "$script"
