import Cocoa
import SwiftUI

// Tab View is the only window DeskWisp places over other apps. It opens on
// request and never decorates or covers them otherwise.
@MainActor final class TilingOverlays {
    private var tabs: TilingTabPanel?
    private var switcher: TilingSwitcherModel?

    func showTabView(windows: [TiledWindowChoice], selected: WindowReference?, select: @escaping (WindowReference) -> Void, cancel: @escaping () -> Void) {
        hideTabView()
        let state = TilingSwitcherModel(windows: windows, selected: selected, select: select, cancel: cancel)
        switcher = state
        let screen = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main
        guard let screen else { return }
        let size = CGSize(width: min(850, screen.visibleFrame.width - 80), height: min(580, screen.visibleFrame.height - 80))
        let panel = TilingTabPanel(contentRect: CGRect(x: screen.visibleFrame.midX - size.width / 2, y: screen.visibleFrame.midY - size.height / 2, width: size.width, height: size.height), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.state = state; panel.backgroundColor = .clear; panel.isOpaque = false; panel.hasShadow = true
        panel.level = .popUpMenu; panel.hidesOnDeactivate = false; panel.isReleasedWhenClosed = false
        panel.contentView = NSHostingView(rootView: TilingSwitcherView(state: state))
        panel.makeKeyAndOrderFront(nil); tabs = panel
    }
    func hideTabView() { tabs?.orderOut(nil); tabs = nil; switcher = nil }
    func advanceTabView() { switcher?.advance(1) }
    func finishTabView() { switcher?.finish() }
}

@MainActor @Observable private final class TilingSwitcherModel {
    var windows: [TiledWindowChoice]
    var selected: WindowReference?
    let select: (WindowReference) -> Void
    let cancel: () -> Void
    init(windows: [TiledWindowChoice], selected: WindowReference?, select: @escaping (WindowReference) -> Void, cancel: @escaping () -> Void) {
        self.windows = windows; self.selected = selected ?? windows.first?.id; self.select = select; self.cancel = cancel
    }
    func advance(_ offset: Int) {
        guard !windows.isEmpty else { return }
        let index = selected.flatMap { selected in windows.firstIndex { $0.id == selected } } ?? 0
        selected = windows[(index + offset + windows.count) % windows.count].id
    }
    func finish() { if let selected { select(selected) } else { cancel() } }
}

private final class TilingTabPanel: NSPanel {
    var state: TilingSwitcherModel?
    override var canBecomeKey: Bool { true }
    override func keyDown(with event: NSEvent) {
        switch event.keyCode {
        case 53: state?.cancel()
        case 36: state?.finish()
        case 48: state?.advance(event.modifierFlags.contains(.shift) ? -1 : 1)
        case 123, 126: state?.advance(-1)
        case 124, 125: state?.advance(1)
        default: super.keyDown(with: event)
        }
    }
    override func flagsChanged(with event: NSEvent) { if !event.modifierFlags.contains(.option) { state?.finish() } }
}

private struct TilingSwitcherView: View {
    @Bindable var state: TilingSwitcherModel
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack { Text("Your windows").font(.system(size: 15, weight: .semibold)); Spacer(); Text("Release ⌥ to switch · Esc to cancel").font(.system(size: 12)).foregroundStyle(Design.muted) }
            ScrollView {
                ForEach(DisplayChoice.current()) { display in
                    let windows = state.windows.filter { $0.displayID == display.id }
                    if !windows.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            Text(display.name).font(.system(size: 12, weight: .medium)).foregroundStyle(Design.muted)
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150))], spacing: 10) {
                                ForEach(windows) { window in
                                    Button { state.select(window.id) } label: {
                                        VStack(spacing: 10) {
                                            Image(nsImage: NSWorkspace.shared.icon(forFile: window.path)).resizable().frame(width: 42, height: 42)
                                            Text(window.name).font(.system(size: 12, weight: .medium)).lineLimit(1)
                                            Text(window.tile.map { "Tile \($0 + 1)" } ?? "Floating").font(.system(size: 12)).foregroundStyle(Design.muted)
                                        }.frame(maxWidth: .infinity).padding(16)
                                            .background(state.selected == window.id ? Design.selected : Design.field, in: RoundedRectangle(cornerRadius: 11))
                                            .overlay(RoundedRectangle(cornerRadius: 11).strokeBorder(state.selected == window.id ? Design.accent : Design.edge))
                                    }.buttonStyle(.plain)
                                }
                            }
                        }.padding(.bottom, 18)
                    }
                }
            }
        }.padding(24).foregroundStyle(Design.text).background(Design.canvas, in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Design.line))
    }
}
