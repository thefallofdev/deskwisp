import AppKit
import SwiftUI

/// Walks through the one permission DeskWisp needs. macOS requires a person to
/// grant it, so this opens the right page, keeps the app within reach of the
/// list, notices the grant and restarts into a working state.
@MainActor final class PermissionGuide: NSObject, NSWindowDelegate {
    static let finishArgument = "--finish-setup"
    private static let settingsID = "com.apple.systempreferences"

    var onOpenSettings: (() -> Void)?
    /// Starts the tools. Returns what is still in the way, if anything.
    var onStart: (() -> String?)?

    private let icon = NSApp.applicationIconImage ?? NSImage()
    private var window: NSWindow?
    private var card: NSPanel?
    private var demonstration: NSPanel?
    private var timer: Timer?
    private var stage = PermissionCardStage.drag
    private var side = PermissionGuideGeometry.Side.below
    private var settingsFrame = CGRect.null
    private var dragging = false
    private var openedSettings = false
    private var sawSettings = false
    private var ticks = 0

    var inProgress: Bool { timer != nil || window?.isVisible == true }

    // MARK: Setup window

    func showWelcome() {
        show(SetupView(icon: icon, primary: { [weak self] in self?.begin() }, secondary: { [weak self] in self?.leave() }))
    }

    func showFinished() {
        let problem = onStart?()
        show(SetupView(icon: icon, finished: true, problem: problem,
                       primary: { [weak self] in if problem == nil { self?.window?.close() } else { self?.showFinished() } },
                       secondary: { [weak self] in self?.leave() }))
    }

    /// Returns to whichever step is under way when the app is opened again.
    func resume() {
        if timer != nil { openSettingsPane() } else { window?.makeKeyAndOrderFront(nil); NSApp.activate(ignoringOtherApps: true) }
    }

    private func leave() { stop(); window?.close(); onOpenSettings?() }

    private func show(_ view: SetupView) {
        let window = self.window ?? {
            let window = NSWindow(contentRect: CGRect(origin: .zero, size: SetupStyle.window), styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
            window.title = "Set up DeskWisp"; window.titleVisibility = .hidden; window.titlebarAppearsTransparent = true
            window.appearance = NSAppearance(named: .darkAqua); window.backgroundColor = .black
            window.isMovableByWindowBackground = true; window.isReleasedWhenClosed = false
            window.collectionBehavior = [.moveToActiveSpace]
            self.window = window
            return window
        }()
        let first = window.contentView is NSHostingView<SetupView> == false
        let host = NSHostingView(rootView: view)
        host.sizingOptions = []; host.safeAreaRegions = []
        window.contentView = host
        if first { window.setContentSize(SetupStyle.window); window.center() }
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    // MARK: System Settings

    func begin() {
        guard timer == nil else { openSettingsPane(); return }
        guard !AXIsProcessTrusted() else { finish(); return }
        stage = .drag; dragging = false; sawSettings = false; settingsFrame = .null; ticks = 0
        openedSettings = NSRunningApplication.runningApplications(withBundleIdentifier: Self.settingsID).isEmpty
        timer = Timer.scheduledTimer(withTimeInterval: 1 / 30, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.tick() } }
        // A build signed differently leaves an entry that looks on but does
        // nothing. DeskWisp has no access here, so clearing its own is safe.
        guard let bundle = Bundle.main.bundleIdentifier else { openSettingsPane(); return }
        let reset = Process()
        reset.executableURL = URL(fileURLWithPath: "/usr/bin/tccutil")
        reset.arguments = ["reset", "Accessibility", bundle]
        reset.standardOutput = FileHandle.nullDevice; reset.standardError = FileHandle.nullDevice
        reset.terminationHandler = { [weak self] _ in Task { @MainActor in if self?.timer != nil { self?.openSettingsPane() } } }
        do { try reset.run() } catch { openSettingsPane() }
    }

    static func openSettingsPane() {
        // macOS 27 renamed this page but kept its Accessibility anchor.
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_Accessibility")!)
    }
    private func openSettingsPane() { Self.openSettingsPane() }

    private func stop() {
        timer?.invalidate(); timer = nil
        card?.close(); card = nil
        demonstration?.close(); demonstration = nil
    }

    private func tick() {
        ticks += 1
        if stage != .allowed, ticks % 15 == 0, AXIsProcessTrusted() { granted(); return }
        let settings = NSRunningApplication.runningApplications(withBundleIdentifier: Self.settingsID).first
        guard let settings, let frame = Self.windowFrame(of: settings.processIdentifier) else {
            hideCard()
            // Closing System Settings early brings the first step back.
            if sawSettings, settings == nil, stage != .allowed { stop(); showWelcome() }
            return
        }
        let front = NSWorkspace.shared.frontmostApplication?.processIdentifier == settings.processIdentifier
        guard front || dragging || stage == .allowed else { hideCard(); return }
        sawSettings = true
        window?.orderOut(nil)
        if frame != settingsFrame || card?.isVisible != true { settingsFrame = frame; place() }
    }

    private func hideCard() { card?.orderOut(nil); demonstration?.orderOut(nil) }

    /// Window bounds are readable without any permission; titles are not used.
    static func windowFrame(of pid: pid_t) -> CGRect? {
        guard let primary = NSScreen.screens.first,
              let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else { return nil }
        let frames = list.compactMap { entry -> CGRect? in
            guard entry[kCGWindowOwnerPID as String] as? pid_t == pid, entry[kCGWindowLayer as String] as? Int == 0,
                  let bounds = entry[kCGWindowBounds as String] as? NSDictionary, let frame = CGRect(dictionaryRepresentation: bounds),
                  frame.width > 400, frame.height > 300 else { return nil }
            return frame
        }
        return frames.max { $0.width * $0.height < $1.width * $1.height }
            .map { PermissionGuideGeometry.appKitFrame($0, primaryHeight: primary.frame.height) }
    }

    // MARK: Card

    private func place() {
        func overlap(_ screen: NSScreen) -> CGFloat { let part = screen.frame.intersection(settingsFrame); return part.isNull ? 0 : part.width * part.height }
        guard let screen = NSScreen.screens.max(by: { overlap($0) < overlap($1) }) else { return }
        let placement = PermissionGuideGeometry.placement(card: SetupStyle.card, settings: settingsFrame, visible: screen.visibleFrame)
        let turned = side != placement.side
        side = placement.side
        let card = self.card ?? Self.overlay(SetupStyle.card)
        self.card = card
        if card.contentView is NSHostingView<PermissionCard> == false || !card.isVisible || turned { renderCard() }
        card.setFrame(placement.frame, display: true)
        card.orderFrontRegardless()
        renderDemonstration()
    }

    private func renderCard() {
        guard let card else { return }
        let view = PermissionCard(icon: icon, appURL: Bundle.main.bundleURL, stage: stage, side: side,
            onDrag: { [weak self] in self?.dragChanged(active: $0, accepted: $1) },
            onReveal: { NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL]) },
            onRestart: { [weak self] in self?.restart() },
            onCancel: { [weak self] in self?.stop(); self?.showWelcome() })
        if let host = card.contentView as? NSHostingView<PermissionCard> { host.rootView = view; return }
        let host = NSHostingView(rootView: view)
        host.sizingOptions = []
        card.contentView = host
    }

    private func renderDemonstration() {
        guard stage == .drag, !dragging, let card, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { demonstration?.orderOut(nil); return }
        let area = settingsFrame.union(card.frame)
        let list = PermissionGuideGeometry.listArea(settingsFrame)
        // SwiftUI measures down from the top of the overlay.
        let start = CGPoint(x: card.frame.minX + 52 - area.minX, y: area.maxY - card.frame.midY)
        let end = CGPoint(x: list.midX - area.minX, y: area.maxY - (list.minY + list.height * 0.55))
        let panel = demonstration ?? Self.overlay(area.size)
        demonstration = panel
        panel.ignoresMouseEvents = true
        let view = DragDemonstration(icon: icon, start: start, end: end)
        if let host = panel.contentView as? NSHostingView<DragDemonstration> { host.rootView = view } else {
            let host = NSHostingView(rootView: view); host.sizingOptions = []; panel.contentView = host
        }
        panel.setFrame(area, display: true)
        panel.orderFrontRegardless()
    }

    private static func overlay(_ size: CGSize) -> NSPanel {
        let panel = NSPanel(contentRect: CGRect(origin: .zero, size: size), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false; panel.backgroundColor = .clear; panel.hasShadow = false
        panel.level = .floating; panel.hidesOnDeactivate = false; panel.isReleasedWhenClosed = false
        panel.appearance = NSAppearance(named: .darkAqua)
        panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        return panel
    }

    private func dragChanged(active: Bool, accepted: Bool) {
        dragging = active
        if accepted { stage = .dropped }
        renderCard(); renderDemonstration()
    }

    // MARK: Finish

    private func granted() {
        stage = .allowed
        renderCard(); renderDemonstration()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) { [weak self] in self?.finish() }
    }

    private func finish() {
        stop()
        if openedSettings { NSRunningApplication.runningApplications(withBundleIdentifier: Self.settingsID).first?.terminate() }
        restart()
    }

    /// macOS 27 can report access while input stays unresponsive until the app
    /// is opened again, so setup always ends in a fresh copy.
    func restart() {
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.createsNewApplicationInstance = true
        configuration.arguments = [Self.finishArgument]
        NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: configuration) { app, _ in
            let opened = app != nil
            Task { @MainActor in if opened { NSApp.terminate(nil) } else { self.showFinished() } }
        }
    }
}
