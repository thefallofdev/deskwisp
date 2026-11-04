import Cocoa
import SwiftUI

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate {
    var model: AppModel!
    var window: NSWindow!
    var statusItem: NSStatusItem!
    var toggleItem: NSMenuItem!
    let popover = NSPopover()
    var statusMenu: NSMenu!
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        model = AppModel()
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1060, height: 870), styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
        window.title = "DeskWisp"; window.titlebarAppearsTransparent = true
        window.isReleasedWhenClosed = false; window.minSize = NSSize(width: 940, height: 750)
        window.contentView = NSHostingView(rootView: RootView(model: model, initialPage: .layouts))
        window.center()
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = NSImage(systemSymbolName: "wind", accessibilityDescription: "DeskWisp")
        let menu = NSMenu()
        menu.addItem(item("Open DeskWisp…", #selector(showWindow)))
        toggleItem = item("Start tools", #selector(toggle)); menu.addItem(toggleItem)
        menu.addItem(.separator())
        menu.addItem(item("Tile selected display", #selector(tileDisplay)))
        menu.addItem(item("Undo tiling", #selector(undoTiling)))
        menu.addItem(.separator())
        let quit = item("Quit DeskWisp", #selector(quit)); quit.keyEquivalent = "q"; menu.addItem(quit)
        statusMenu = menu
        statusItem.button?.target = self
        statusItem.button?.action = #selector(togglePopover)
        statusItem.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        popover.behavior = .transient
        popover.contentViewController = NSHostingController(rootView: TilingMenuView(model: model) { [weak self] in
            guard let self else { return }; self.popover.performClose(nil)
            self.window.contentView = NSHostingView(rootView: RootView(model: self.model, initialPage: .layouts))
            self.showWindow()
        })
        let appMenu = NSMenu(); let appItem = NSMenuItem(); appItem.submenu = menu; appMenu.addItem(appItem)
        let editItem = NSMenuItem(title: "Edit", action: nil, keyEquivalent: "")
        let editMenu = NSMenu(title: "Edit")
        for (title, selector, key) in [("Undo", Selector(("undo:")), "z"), ("Cut", #selector(NSText.cut(_:)), "x"), ("Copy", #selector(NSText.copy(_:)), "c"), ("Paste", #selector(NSText.paste(_:)), "v"), ("Select All", #selector(NSText.selectAll(_:)), "a")] {
            editMenu.addItem(NSMenuItem(title: title, action: selector, keyEquivalent: key))
        }
        editItem.submenu = editMenu; appMenu.addItem(editItem); NSApp.mainMenu = appMenu
        model.onStatusChange = { [weak self] in self?.toggleItem.title = self?.model.active == true ? "Pause tools" : "Start tools" }
        showWindow()
    }
    func item(_ title: String, _ action: Selector) -> NSMenuItem { let item = NSMenuItem(title: title, action: action, keyEquivalent: ""); item.target = self; return item }
    @objc func showWindow() { window.makeKeyAndOrderFront(nil); NSApp.activate(ignoringOtherApps: true) }
    @objc func togglePopover() {
        guard let button = statusItem.button else { return }
        if let event = NSApp.currentEvent, event.type == .rightMouseUp {
            NSMenu.popUpContextMenu(statusMenu, with: event, for: button); return
        }
        if popover.isShown { popover.performClose(nil); return }
        model.layoutMode = .tiling
        if let display = model.displays.first(where: { $0.frame.contains(NSEvent.mouseLocation) }) { model.targetDisplay = display.id }
        model.tiling.refreshChoices()
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
    }
    @objc func toggle() { model.toggleActive() }
    @objc func tileDisplay() { model.tiling.tileNow(displayID: model.targetDisplay) }
    @objc func undoTiling() { model.tiling.undo() }
    @objc func quit() { NSApp.terminate(nil) }
    func applicationWillTerminate(_ notification: Notification) { model.pause() }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool { showWindow(); return true }
}

if CommandLine.arguments.contains("--self-test") { runSelfTests() }
let app = NSApplication.shared
let delegate = MainActor.assumeIsolated { AppDelegate() }
app.delegate = delegate
app.run()
