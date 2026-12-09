import Cocoa
import Quartz

@MainActor final class ScreenshotThumbnail: NSObject {
    private final class Panel: NSPanel {
        override var canBecomeKey: Bool { false }
        override var canBecomeMain: Bool { false }
    }

    private final class Button: NSButton {
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    }

    private var panel: NSPanel?
    private var preview: QLPreviewView?
    private var fileURL: URL?
    private var dismissal: Timer?

    func show(fileURL: URL, nearQuartzPoint point: CGPoint) {
        // Match Quartz display bounds directly. AppKit uses a different vertical
        // origin, especially when an external monitor is above the built-in one.
        let screen = NSScreen.screens.first { screen in
            guard let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else { return false }
            return CGDisplayBounds(id.uint32Value).contains(point)
        }
        guard fileURL.isFileURL, let screen else { dismiss(); return }
        let panel = self.panel ?? makePanel()
        self.panel = panel
        self.fileURL = fileURL
        preview?.previewItem = fileURL as NSURL

        let workArea = screen.visibleFrame
        let margin: CGFloat = 16
        let width = min(196, max(1, workArea.width - 2 * margin))
        let height = min(132, max(1, workArea.height - 2 * margin))
        panel.setFrame(NSRect(x: workArea.maxX - margin - width, y: workArea.minY + margin,
                              width: width, height: height), display: true)
        panel.orderFrontRegardless()
        updateDismissal()
    }

    @objc func dismiss() {
        dismissal?.invalidate()
        dismissal = nil
        panel?.orderOut(nil)
        preview?.previewItem = nil
        fileURL = nil
    }

    private func makePanel() -> NSPanel {
        let bounds = NSRect(x: 0, y: 0, width: 196, height: 132)
        let panel = Panel(contentRect: bounds, styleMask: [.borderless, .nonactivatingPanel],
                          backing: .buffered, defer: false)
        panel.title = "Screenshot thumbnail"
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.isExcludedFromWindowsMenu = true
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.transient, .moveToActiveSpace, .fullScreenAuxiliary, .ignoresCycle]
        // This interactive window participates in DeskWisp's existing hit-test guard.
        panel.ignoresMouseEvents = false

        let surface = NSVisualEffectView(frame: bounds)
        surface.material = .popover
        surface.state = .active
        surface.wantsLayer = true
        surface.layer?.cornerRadius = 12
        surface.layer?.masksToBounds = true
        panel.contentView = surface

        // Give Quick Look only the URL of the saved image. macOS renders its preview.
        if let preview = QLPreviewView(frame: bounds.insetBy(dx: 4, dy: 4), style: .compact) {
            preview.autoresizingMask = [.width, .height]
            surface.addSubview(preview)
            self.preview = preview
        }

        let open = Button(frame: bounds)
        open.autoresizingMask = [.width, .height]
        open.title = preview == nil ? "Open in Preview" : ""
        open.isBordered = false
        open.target = self
        open.action = #selector(openCapture)
        open.toolTip = "Open screenshot in Preview"
        open.setAccessibilityLabel("Open screenshot in Preview")
        surface.addSubview(open)

        let close = Button(frame: NSRect(x: bounds.maxX - 28, y: bounds.maxY - 28, width: 22, height: 22))
        close.autoresizingMask = [.minXMargin, .minYMargin]
        close.title = ""
        close.image = NSImage(systemSymbolName: "xmark", accessibilityDescription: nil)
        close.symbolConfiguration = .init(pointSize: 10, weight: .bold)
        close.isBordered = false
        close.contentTintColor = .white
        close.wantsLayer = true
        close.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.72).cgColor
        close.layer?.cornerRadius = 11
        close.target = self
        close.action = #selector(dismiss)
        close.toolTip = "Dismiss thumbnail"
        close.setAccessibilityLabel("Dismiss thumbnail")
        surface.addSubview(close)
        surface.addTrackingArea(NSTrackingArea(rect: .zero,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
        return panel
    }

    @objc(mouseEntered:) private func mouseEntered(with event: NSEvent) { updateDismissal() }
    @objc(mouseExited:) private func mouseExited(with event: NSEvent) { updateDismissal() }

    private func updateDismissal() {
        dismissal?.invalidate()
        dismissal = nil
        guard let panel, panel.isVisible, !panel.frame.contains(NSEvent.mouseLocation) else { return }
        let timer = Timer(timeInterval: 6, target: self, selector: #selector(timerFired(_:)), userInfo: nil, repeats: false)
        RunLoop.main.add(timer, forMode: .common)
        dismissal = timer
    }

    @objc private func timerFired(_ timer: Timer) {
        if let panel, panel.frame.contains(NSEvent.mouseLocation) { updateDismissal() }
        else { dismiss() }
    }

    @objc private func openCapture() {
        guard let fileURL else { return }
        dismiss()
        NSWorkspace.shared.open([fileURL], withApplicationAt: URL(fileURLWithPath: "/System/Applications/Preview.app"),
                                configuration: .init()) { _, error in
            if error != nil { DispatchQueue.main.async { NSSound.beep() } }
        }
    }
}
