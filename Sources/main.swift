import Cocoa
import SwiftUI

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate {
    var model: AppModel!
    var window: NSWindow!
    var statusItem: NSStatusItem!
    var toggleItem: NSMenuItem!
    let panel = MenuPanel()
    var statusMenu: NSMenu!
    var captureWindowBehavior: NSWindow.CollectionBehavior?
    var guide: PermissionGuide!
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Readable only while macOS is delivering the launch event.
        let atLogin = LoginItem.launchedAtLogin
        NSApp.setActivationPolicy(.accessory)
        NSApp.appearance = NSAppearance(named: .darkAqua)
        model = AppModel()
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 940, height: 700), styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
        // A laptop screen can be shorter than the preferred window.
        if let available = NSScreen.main?.visibleFrame.size {
            var frame = window.frame
            frame.size = NSSize(width: min(frame.width, available.width), height: min(frame.height, available.height))
            window.setFrame(frame, display: false)
        }
        window.title = "DeskWisp"; window.titlebarAppearsTransparent = true; window.titleVisibility = .hidden
        window.backgroundColor = .black
        window.isReleasedWhenClosed = false; window.minSize = NSSize(width: 760, height: 520)
        window.center()
        model.tiling.onCaptureSessionChanged = { [weak self] capturing in
            guard let self else { return }
            if capturing {
                self.captureWindowBehavior = self.window.collectionBehavior
                self.window.collectionBehavior.remove(.moveToActiveSpace)
                self.window.collectionBehavior.insert(.canJoinAllSpaces)
            } else if let previous = self.captureWindowBehavior {
                self.window.collectionBehavior = previous
                self.captureWindowBehavior = nil
            }
        }
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.setAccessibilityLabel("DeskWisp")
        let menu = NSMenu()
        menu.addItem(item("Settings…", #selector(showWindow), key: ","))
        toggleItem = item("Start tools", #selector(toggle)); menu.addItem(toggleItem)
        menu.addItem(.separator())
        menu.addItem(item("Tile selected display", #selector(tileDisplay)))
        menu.addItem(item("Undo last move", #selector(undoTiling)))
        menu.addItem(.separator())
        let quit = item("Quit DeskWisp", #selector(quit)); quit.keyEquivalent = "q"; menu.addItem(quit)
        statusMenu = menu
        statusItem.button?.target = self
        statusItem.button?.action = #selector(togglePopover)
        statusItem.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        let appMenu = NSMenu(); let appItem = NSMenuItem(); appItem.submenu = menu; appMenu.addItem(appItem)
        let editItem = NSMenuItem(title: "Edit", action: nil, keyEquivalent: "")
        let editMenu = NSMenu(title: "Edit")
        for (title, selector, key) in [("Undo", Selector(("undo:")), "z"), ("Cut", #selector(NSText.cut(_:)), "x"), ("Copy", #selector(NSText.copy(_:)), "c"), ("Paste", #selector(NSText.paste(_:)), "v"), ("Select All", #selector(NSText.selectAll(_:)), "a")] {
            editMenu.addItem(NSMenuItem(title: title, action: selector, keyEquivalent: key))
        }
        editItem.submenu = editMenu; appMenu.addItem(editItem); NSApp.mainMenu = appMenu
        model.onStatusChange = { [weak self] in self?.updateStatusItem() }
        updateStatusItem()
        guide = PermissionGuide()
        guide.onOpenSettings = { [weak self] in self?.showWindow() }
        guide.onStart = { [weak self] in
            guard let model = self?.model else { return nil }
            if !model.active { model.toggleActive() }
            return model.active ? nil : model.message
        }
        model.onNeedsPermission = { [weak self] in self?.panel.close(); self?.guide.begin() }
        if !model.trusted { guide.showWelcome() }
        else {
            LoginItem.enableOnce()
            model.start()
            if CommandLine.arguments.contains(PermissionGuide.finishArgument) { guide.showFinished() }
            else if !atLogin { showWindow() }
        }
    }
    func item(_ title: String, _ action: Selector, key: String = "") -> NSMenuItem { let item = NSMenuItem(title: title, action: action, keyEquivalent: key); item.target = self; return item }
    @objc func showWindow() {
        panel.close()
        // Build the pages when they are first needed; most launches never open them.
        if window.contentView is NSHostingView<RootView> == false {
            let host = NSHostingView(rootView: RootView(model: model))
            host.sizingOptions = []
            window.contentView = host
        }
        model.refreshLogin(); model.tiling.refreshChoices()
        window.makeKeyAndOrderFront(nil); NSApp.activate(ignoringOtherApps: true)
    }
    private func updateStatusItem() {
        toggleItem.title = model.active ? "Pause everything" : "Start tools"
        let attention = !model.trusted || !model.conflicts.isEmpty
        let state = attention ? "Needs you" : (model.active ? "Active" : "Paused")
        guard statusItem.button?.toolTip != "DeskWisp · \(state)" else { return }
        statusItem.button?.image = WispMark.menuBarImage(attention: attention)
        statusItem.button?.appearsDisabled = !attention && !model.active
        statusItem.button?.toolTip = "DeskWisp · \(state)"
        statusItem.button?.setAccessibilityValue(state)
    }
    @objc func togglePopover() {
        guard let button = statusItem.button else { return }
        if let event = NSApp.currentEvent, event.type == .rightMouseUp {
            NSMenu.popUpContextMenu(statusMenu, with: event, for: button); return
        }
        if panel.isShown { panel.close(); return }
        if panel.justClosed { return }
        guard let statusWindow = button.window else { return }
        let anchor = statusWindow.convertToScreen(button.convert(button.bounds, to: nil))
        let screens = NSScreen.screens
        let anchoredScreen = TilingPopoverGeometry.screenIndex(containing: anchor, in: screens.map(\.frame)).map { screens[$0] }
        guard let screen = anchoredScreen ?? statusWindow.screen else { return }
        model.targetDisplay = DisplayChoice.identifier(for: screen)
        model.tiling.refreshChoices()
        let proposal = TilingPopoverGeometry.contentSize(fitting: TilingPopoverGeometry.maximumSize, below: anchor, in: screen.visibleFrame)
        let menu = TilingMenuView(model: model, width: proposal.width) { [weak self] in
            self?.showWindow()
        }
        // Measure once, then keep later rows inside a fixed scrolling viewport
        // rather than letting them move the window.
        let measuring = NSHostingController(rootView: menu)
        measuring.sizingOptions = []
        let fitted = measuring.sizeThatFits(in: CGSize(width: proposal.width, height: .greatestFiniteMagnitude))
        let size = TilingPopoverGeometry.contentSize(fitting: fitted, below: anchor, in: screen.visibleFrame)
        panel.show(TilingPopoverViewport(size: size) { menu }, size: size, below: anchor, in: screen.visibleFrame)
    }
    @objc func toggle() { model.toggleActive() }
    @objc func tileDisplay() { model.tiling.tileNow(displayID: model.targetDisplay) }
    @objc func undoTiling() { model.tiling.undo() }
    @objc func quit() { NSApp.terminate(nil) }
    func applicationWillTerminate(_ notification: Notification) { model.pause() }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool { if guide.inProgress { guide.resume() } else { showWindow() }; return true }
}

if CommandLine.arguments.contains("--self-test") { runSelfTests() }
let app = NSApplication.shared
let delegate = MainActor.assumeIsolated { AppDelegate() }
app.delegate = delegate
app.run()
