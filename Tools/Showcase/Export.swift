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
        let pages: [(ToolPage, String, LayoutPageMode?)] = [
            (.layouts, "01-window-layouts", .tiling),
            (.layouts, "01-window-layouts-compact", .tiling),
            (.mouse, "02-mouse-buttons", nil),
            (.scrolling, "03-scrolling", nil),
            (.spaces, "04-instant-spaces", nil),
            (.screenshots, "05-screenshots", nil),
            (.screenshots, "05-screenshots-compact", nil),
            (.layouts, "06-window-setups", .setups),
            (.layouts, "09-tiling-menu", nil),
            (.layouts, "10-layout-shortcuts", nil),
            (.layouts, "11-menu-first-open", nil),
            (.layouts, "12-menu-short-screen", nil),
            (.layouts, "13-floating-windows", .tiling),
            (.layouts, "13-floating-windows-compact", .tiling),
            (.layouts, "14-all-desktop-setup", .setups),
            (.layouts, "14-all-desktop-setup-compact", .setups),
            (.layouts, "15-saved-desktops", nil),
            (.layouts, "16-setup-capture", .setups),
            (.layouts, "16-setup-capture-compact", .setups)
        ]
        for dark in [true, false] {
            let theme = dark ? "dark" : "light"
            let appearance = NSAppearance(named: dark ? .darkAqua : .aqua)!
            app.appearance = appearance
            for (page, name, layoutMode) in pages {
                if let filter = ProcessInfo.processInfo.environment["DESKWISP_SHOWCASE_FILTER"], !name.contains(filter) { continue }
                let height: CGFloat = switch page {
                case .layouts, .screenshots: name.hasSuffix("compact") ? 750 : 870
                case .scrolling: 980
                default: 760
                }
                let model = AppModel()
                if let layoutMode { model.layoutMode = layoutMode }
                if ["13-", "14-", "15-", "16-"].contains(where: { name.hasPrefix($0) }) {
                    model.showDockedDesktops(capturing: name.hasPrefix("16-setup-capture"))
                }
                let size: CGSize
                switch name {
                case "09-tiling-menu": size = CGSize(width: 340, height: 650)
                case "10-layout-shortcuts": size = CGSize(width: 680, height: 1040)
                case "15-saved-desktops": size = CGSize(width: 840, height: 1080)
                case "11-menu-first-open", "12-menu-short-screen":
                    size = popoverSize(model: model, shortScreen: name == "12-menu-short-screen")
                default: size = CGSize(width: name.hasSuffix("compact") ? 940 : 1060, height: height)
                }
                let content: AnyView
                switch name {
                case "09-tiling-menu": content = AnyView(TilingMenuView(model: model, onOpen: {}).frame(width: size.width, height: size.height, alignment: .top).background(Design.canvas))
                case "10-layout-shortcuts": content = AnyView(ScrollView { TilingShortcutGuide(controller: model.tiling).padding(22) }.frame(width: size.width, height: size.height).background(Design.canvas))
                case "15-saved-desktops": content = AnyView(ScrollView { TilingSetupsView(controller: model.tiling, expandSavedDesktops: true).padding(32) }.frame(width: size.width, height: size.height).background(Design.canvas))
                case "11-menu-first-open", "12-menu-short-screen":
                    content = AnyView(TilingPopoverViewport(size: size) {
                        TilingMenuView(model: model, width: size.width, onOpen: {})
                    })
                default: content = AnyView(RootView(model: model, initialPage: page))
                }
                let view = content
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
    // Measure the first layout before it receives a window, just as the status
    // item does. The short display uses negative coordinates to cover a monitor
    // positioned below the main display without interacting with a real desktop.
    private static func popoverSize(model: AppModel, shortScreen: Bool) -> CGSize {
        let visible = shortScreen ? CGRect(x: -1280, y: -1048, width: 1280, height: 543)
                                  : CGRect(x: 0, y: 40, width: 1512, height: 917)
        let anchor = CGRect(x: visible.maxX - 100, y: visible.maxY, width: 24, height: 25)
        let proposal = TilingPopoverGeometry.contentSize(fitting: TilingPopoverGeometry.maximumSize, below: anchor, in: visible)
        let host = NSHostingController(rootView: TilingMenuView(model: model, width: proposal.width, onOpen: {}))
        host.sizingOptions = []
        let desired = host.sizeThatFits(in: CGSize(width: proposal.width, height: .greatestFiniteMagnitude))
        return TilingPopoverGeometry.contentSize(fitting: desired, below: anchor, in: visible)
    }
    enum ExportError: Error { case usage, bitmap }
}
