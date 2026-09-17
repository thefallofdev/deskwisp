import AppKit
import SwiftUI

// Draw native controls in their focused-window appearance without showing or
// activating a window on the user's desktop.
@MainActor private final class ShowcaseWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
    override var isKeyWindow: Bool { true }
    override var isMainWindow: Bool { true }
}

@main @MainActor enum ShowcaseExport {
    static func main() throws {
        guard CommandLine.arguments.count == 3 else {
            throw ExportError.usage
        }
        let destination = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        let iconURL = URL(fileURLWithPath: CommandLine.arguments[2])
        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        app.applicationIconImage = NSImage(contentsOf: iconURL)
        app.applicationIconImage.setName(NSImage.applicationIconName)
        let pages: [(ToolPage, String)] = [
            (.layouts, "01-window-layouts"), (.mouse, "02-mouse-buttons"),
            (.scrolling, "03-scrolling"), (.spaces, "04-instant-spaces"), (.screenshots, "05-screenshots")
        ]
        for dark in [true, false] {
            let theme = dark ? "dark" : "light"
            let appearance = NSAppearance(named: dark ? .darkAqua : .aqua)!
            app.appearance = appearance
            for (page, name) in pages {
                let height: CGFloat = switch page {
                case .layouts: 1120
                case .scrolling: 980
                case .screenshots: 1000
                default: 760
                }
                let size = CGSize(width: 1120, height: height)
                let view = RootView(model: AppModel(), initialPage: page)
                    .environment(\.colorScheme, dark ? .dark : .light)
                    .environment(\.controlActiveState, .key)
                    .environment(\.appearsActive, true)
                    .environment(\.locale, Locale(identifier: "en_US"))
                let host = NSHostingView(rootView: view)
                let window = ShowcaseWindow(contentRect: CGRect(origin: .zero, size: size),
                                      styleMask: [.borderless], backing: .buffered, defer: false)
                window.isReleasedWhenClosed = false
                window.appearance = appearance
                window.contentView = host
                host.frame = CGRect(origin: .zero, size: size)
                window.makeKey()
                host.layoutSubtreeIfNeeded()
                // Native controls need a run-loop pass, even in an unshown window.
                RunLoop.main.run(until: Date().addingTimeInterval(0.15))
                host.layoutSubtreeIfNeeded()
                guard let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil,
                    pixelsWide: Int(size.width * 2), pixelsHigh: Int(size.height * 2),
                    bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                    isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else {
                    throw ExportError.bitmap
                }
                bitmap.size = size
                appearance.performAsCurrentDrawingAppearance {
                    host.cacheDisplay(in: host.bounds, to: bitmap)
                }
                guard let png = bitmap.representation(using: .png, properties: [:]) else { throw ExportError.bitmap }
                let file = destination.appendingPathComponent("deskwisp-\(name)-\(theme)@2x.png")
                try png.write(to: file, options: .atomic)
                print("Exported \(file.lastPathComponent) · \(bitmap.pixelsWide) × \(bitmap.pixelsHigh)")
                window.close()
            }
        }
    }
    enum ExportError: Error { case usage, bitmap }
}
