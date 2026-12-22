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
        let window = CGSize(width: 940, height: 700), small = CGSize(width: 760, height: 520)
        let pages: [(String, CGSize, (AppModel) -> AnyView)] = [
            ("01-windows", CGSize(width: 940, height: 860), { AnyView(RootView(model: $0, initialPage: .windows)) }),
            ("01-windows-compact", small, { AnyView(RootView(model: $0, initialPage: .windows)) }),
            ("02-desks", window, { $0.showDockedDesktops(); return AnyView(RootView(model: $0, initialPage: .desks)) }),
            ("02-desks-compact", small, { $0.showDockedDesktops(); return AnyView(RootView(model: $0, initialPage: .desks)) }),
            ("03-mouse", CGSize(width: 940, height: 860), { AnyView(RootView(model: $0, initialPage: .mouse)) }),
            ("03-mouse-compact", small, { AnyView(RootView(model: $0, initialPage: .mouse)) }),
            ("04-general", window, { AnyView(RootView(model: $0, initialPage: .general)) }),
            ("05-access-needed", window, { $0.trusted = false; $0.active = false; $0.message = "Device Control access is needed."; return AnyView(RootView(model: $0, initialPage: .general)) }),
            ("06-panel", .zero, { AnyView(TilingMenuView(model: $0, onOpen: {})) }),
            ("06-panel-docked", .zero, { $0.showDockedDesktops(); return AnyView(TilingMenuView(model: $0, onOpen: {})) }),
            ("06-panel-access", .zero, { $0.trusted = false; $0.active = false; return AnyView(TilingMenuView(model: $0, onOpen: {})) }),
            ("06-panel-short-screen", .zero, { AnyView(TilingMenuView(model: $0, onOpen: {})) }),
            ("06-panel-restoring", .zero, { $0.showRestore(placing: true); return AnyView(TilingMenuView(model: $0, onOpen: {})) }),
            ("06-panel-other-desktops", .zero, { $0.showRestore(placing: false); return AnyView(TilingMenuView(model: $0, onOpen: {})) }),
            ("07-desks-new", CGSize(width: 940, height: 420), { $0.forgetEverything(); return AnyView(RootView(model: $0, initialPage: .desks)) }),
            ("08-other-desk", CGSize(width: 720, height: 900), { model in model.showDockedDesktops(); return AnyView(ScrollView { VStack(alignment: .leading, spacing: 20) { TilingDesksView(controller: model.tiling, opened: Set(model.tiling.otherDesks.map(\.id))) }.padding(24) }.foregroundStyle(Design.text).background(Design.canvas)) }),
            ("09-shortcuts", CGSize(width: 640, height: 900), { model in AnyView(ScrollView { TilingShortcutGuide(controller: model.tiling).padding(20) }.foregroundStyle(Design.text).background(Design.canvas)) }),
            ("10-window-list", CGSize(width: 640, height: 260), { $0.showDockedDesktops(); return AnyView(TilingWindowsList(controller: $0.tiling, displayID: $0.targetDisplay).padding(20).frame(maxHeight: .infinity, alignment: .top).foregroundStyle(Design.text).background(Design.canvas)) })
        ]
        let appearance = NSAppearance(named: .darkAqua)!
        app.appearance = appearance
        do {
            for (name, fixedSize, make) in pages {
                if let filter = ProcessInfo.processInfo.environment["DESKWISP_SHOWCASE_FILTER"], !name.contains(filter) { continue }
                let model = AppModel()
                var content = make(model)
                var size = fixedSize
                if name.hasPrefix("06-") {
                    size = popoverSize(content, shortScreen: name.hasSuffix("short-screen"))
                    let panel = content
                    content = AnyView(TilingPopoverViewport(size: size) { panel })
                }
                let view = content
                    .environment(\.colorScheme, .dark)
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
                let file = destination.appendingPathComponent("deskwisp-\(name)@2x.png")
                try png.write(to: file, options: .atomic)
                print("Exported \(file.lastPathComponent) · \(bitmap.pixelsWide) × \(bitmap.pixelsHigh)")
                window.close()
            }
        }
    }
    // Measure the first layout before it receives a window, just as the status
    // item does. The short display uses negative coordinates to cover a monitor
    // positioned below the main display without interacting with a real desktop.
    private static func popoverSize(_ content: AnyView, shortScreen: Bool) -> CGSize {
        let visible = shortScreen ? CGRect(x: -1280, y: -1048, width: 1280, height: 543)
                                  : CGRect(x: 0, y: 40, width: 1512, height: 917)
        let anchor = CGRect(x: visible.maxX - 100, y: visible.maxY, width: 24, height: 25)
        let proposal = TilingPopoverGeometry.contentSize(fitting: TilingPopoverGeometry.maximumSize, below: anchor, in: visible)
        let host = NSHostingController(rootView: content)
        host.sizingOptions = []
        let desired = host.sizeThatFits(in: CGSize(width: proposal.width, height: .greatestFiniteMagnitude))
        return TilingPopoverGeometry.contentSize(fitting: desired, below: anchor, in: visible)
    }
    enum ExportError: Error { case usage, bitmap }
}
