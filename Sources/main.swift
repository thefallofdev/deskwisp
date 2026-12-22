import Cocoa
import SwiftUI

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate {
    var model: AppModel!
    var window: NSWindow!
    var statusItem: NSStatusItem!
    var toggleItem: NSMenuItem!
    let popover = NSPopover()
    var statusMenu: NSMenu!
    var captureWindowBehavior: NSWindow.CollectionBehavior?
    var guide: PermissionGuide!
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        model = AppModel()
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1060, height: 870), styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
        // A laptop screen can be shorter than the preferred window.
        if let available = NSScreen.main?.visibleFrame.size {
            var frame = window.frame
            frame.size = NSSize(width: min(frame.width, available.width), height: min(frame.height, available.height))
            window.setFrame(frame, display: false)
        }
        window.title = "DeskWisp"; window.titlebarAppearsTransparent = true
        window.isReleasedWhenClosed = false; window.minSize = NSSize(width: 940, height: 750)
        window.contentView = NSHostingView(rootView: RootView(model: model, initialPage: .layouts))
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
        statusItem.button?.image = NSImage(systemSymbolName: "wind", accessibilityDescription: "DeskWisp")
        let menu = NSMenu()
        menu.addItem(item("Open DeskWisp…", #selector(showWindow)))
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
        popover.behavior = .transient
        popover.animates = false
        let appMenu = NSMenu(); let appItem = NSMenuItem(); appItem.submenu = menu; appMenu.addItem(appItem)
        let editItem = NSMenuItem(title: "Edit", action: nil, keyEquivalent: "")
        let editMenu = NSMenu(title: "Edit")
        for (title, selector, key) in [("Undo", Selector(("undo:")), "z"), ("Cut", #selector(NSText.cut(_:)), "x"), ("Copy", #selector(NSText.copy(_:)), "c"), ("Paste", #selector(NSText.paste(_:)), "v"), ("Select All", #selector(NSText.selectAll(_:)), "a")] {
            editMenu.addItem(NSMenuItem(title: title, action: selector, keyEquivalent: key))
        }
        editItem.submenu = editMenu; appMenu.addItem(editItem); NSApp.mainMenu = appMenu
        model.onStatusChange = { [weak self] in self?.toggleItem.title = self?.model.active == true ? "Pause tools" : "Start tools" }
        guide = PermissionGuide()
        guide.onOpenSettings = { [weak self] in self?.showWindow() }
        guide.onStart = { [weak self] in
            guard let model = self?.model else { return nil }
            if !model.active { model.toggleActive() }
            return model.active ? nil : model.message
        }
        model.onNeedsPermission = { [weak self] in self?.popover.performClose(nil); self?.guide.begin() }
        if !model.trusted { guide.showWelcome() }
        else if CommandLine.arguments.contains(PermissionGuide.finishArgument) { guide.showFinished() }
        else { showWindow() }
    }
    func item(_ title: String, _ action: Selector) -> NSMenuItem { let item = NSMenuItem(title: title, action: action, keyEquivalent: ""); item.target = self; return item }
    @objc func showWindow() { window.makeKeyAndOrderFront(nil); NSApp.activate(ignoringOtherApps: true) }
    @objc func togglePopover() {
        guard let button = statusItem.button else { return }
        if let event = NSApp.currentEvent, event.type == .rightMouseUp {
            NSMenu.popUpContextMenu(statusMenu, with: event, for: button); return
        }
        if popover.isShown { popover.performClose(nil); return }
        guard let statusWindow = button.window else { return }
        let anchor = statusWindow.convertToScreen(button.convert(button.bounds, to: nil))
        let screens = NSScreen.screens
        let anchoredScreen = TilingPopoverGeometry.screenIndex(containing: anchor, in: screens.map(\.frame)).map { screens[$0] }
        guard let screen = anchoredScreen ?? statusWindow.screen else { return }
        model.layoutMode = .tiling
        model.targetDisplay = DisplayChoice.identifier(for: screen)
        model.tiling.refreshChoices()
        let proposal = TilingPopoverGeometry.contentSize(fitting: TilingPopoverGeometry.maximumSize, below: anchor, in: screen.visibleFrame)
        let menu = TilingMenuView(model: model, width: proposal.width) { [weak self] in
            guard let self else { return }; self.popover.performClose(nil)
            self.window.contentView = NSHostingView(rootView: RootView(model: self.model, initialPage: .layouts))
            self.showWindow()
        }
        let hosting = NSHostingController(rootView: AnyView(menu))
        // Automatic intrinsic-size changes can arrive after AppKit anchors a
        // newly opened popover. Measure now, then keep those changes inside a
        // fixed scrolling viewport rather than letting them move its window.
        hosting.sizingOptions = []
        let fitted = hosting.sizeThatFits(in: CGSize(width: proposal.width, height: .greatestFiniteMagnitude))
        let size = TilingPopoverGeometry.contentSize(fitting: fitted, below: anchor, in: screen.visibleFrame)
        hosting.rootView = AnyView(TilingPopoverViewport(size: size) { menu })
        hosting.preferredContentSize = size
        hosting.view.setFrameSize(size)
        hosting.view.layoutSubtreeIfNeeded()
        popover.contentViewController = hosting
        popover.contentSize = size
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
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
