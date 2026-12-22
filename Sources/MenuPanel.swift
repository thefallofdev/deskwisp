import AppKit
import SwiftUI

/// The black panel under the menu-bar icon. A system popover would wrap it in a
/// second, translucent frame. It closes like a menu: click away, Escape, or
/// change desktop.
@MainActor final class MenuPanel: NSObject, NSWindowDelegate {
    private final class Window: NSPanel {
        var onCancel: (() -> Void)?
        override var canBecomeKey: Bool { true }
        override func cancelOperation(_ sender: Any?) { onCancel?() }
    }
    private(set) var window: NSPanel?
    private var clickMonitor: Any?
    private var spaceObserver: NSObjectProtocol?
    private var closedAt = -1.0
    var isShown: Bool { window != nil }
    /// The click that closes the panel can be the one on its own icon.
    var justClosed: Bool { ProcessInfo.processInfo.systemUptime - closedAt < 0.25 }

    func show(_ content: some View, size: CGSize, below anchor: CGRect, in visibleFrame: CGRect) {
        close()
        let panel = Window(contentRect: CGRect(origin: TilingPopoverGeometry.origin(size: size, below: anchor, in: visibleFrame), size: size),
                           styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false; panel.backgroundColor = .clear; panel.hasShadow = true
        panel.level = .popUpMenu; panel.hidesOnDeactivate = false; panel.isReleasedWhenClosed = false
        panel.appearance = NSAppearance(named: .darkAqua)
        panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        panel.onCancel = { [weak self] in self?.close() }
        let host = NSHostingView(rootView: content
            .background(Design.canvas).clipShape(RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Design.line).allowsHitTesting(false)))
        host.sizingOptions = []
        panel.contentView = host
        panel.delegate = self
        window = panel
        host.layoutSubtreeIfNeeded()
        panel.makeKeyAndOrderFront(nil)
        clickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) { [weak self] _ in MainActor.assumeIsolated { self?.close() } }
        spaceObserver = NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.close() }
        }
    }
    func close() {
        guard let panel = window else { return }
        window = nil; closedAt = ProcessInfo.processInfo.systemUptime
        if let clickMonitor { NSEvent.removeMonitor(clickMonitor) }
        if let spaceObserver { NSWorkspace.shared.notificationCenter.removeObserver(spaceObserver) }
        clickMonitor = nil; spaceObserver = nil
        panel.delegate = nil; panel.orderOut(nil); panel.contentView = nil
    }
    func windowDidResignKey(_ notification: Notification) { close() }
}
