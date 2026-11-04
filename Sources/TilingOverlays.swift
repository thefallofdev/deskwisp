import Cocoa
import SwiftUI

// Every decoration is nonactivating and click-through. Only the small, explicit
// action panel and switcher accept clicks; ordinary app input passes through.
@MainActor final class TilingOverlays {
    private var borders: [WindowReference: NSPanel] = [:]
    private var grips: [NSPanel] = []
    private var dimmers: [NSPanel] = []
    private var cleanPanel: NSPanel?
    private var quickPanel: NSPanel?
    private var tabs: TilingTabPanel?
    private var switcher: TilingSwitcherModel?

    private func panel(frame: CGRect, interactive: Bool = false) -> NSPanel {
        let panel = NSPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false; panel.backgroundColor = .clear; panel.hasShadow = false
        panel.ignoresMouseEvents = !interactive; panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.transient, .fullScreenAuxiliary]
        panel.isReleasedWhenClosed = false
        return panel
    }
    func hideAll() {
        borders.values.forEach { $0.orderOut(nil) }; borders.removeAll()
        grips.forEach { $0.orderOut(nil) }; grips.removeAll()
        dimmers.forEach { $0.orderOut(nil) }; dimmers.removeAll()
        hideCleanSpace(); hideQuickActions(); hideTabView()
    }
    func hideCleanSpace() { cleanPanel?.orderOut(nil); cleanPanel = nil }
    func hideQuickActions() { quickPanel?.orderOut(nil); quickPanel = nil }
    func quickActionsContain(_ point: CGPoint) -> Bool { quickPanel?.frame.insetBy(dx: -8, dy: -8).contains(point) == true }

    func update(windows: [WindowArranger.Window], assignments: [String: TilingAssignment], focused: WindowReference?, preferences: TilingPreferences, cleanSpace: Bool, controller: TilingController) {
        let fronts = Set(assignments.values.flatMap(\.visible))
        let active = windows.first { $0.reference == focused }
        let selected = windows.filter { window in
            fronts.contains(window.reference) && (preferences.highlight == .all || (preferences.highlight != .none && window.reference == focused))
        }
        let desired = Set(selected.map(\.reference))
        for key in borders.keys.filter({ !desired.contains($0) }) { borders.removeValue(forKey: key)?.orderOut(nil) }
        for window in selected {
            let thickness = preferences.borderWidth
            let border = borders[window.reference] ?? panel(frame: window.frame.insetBy(dx: -thickness, dy: -thickness))
            border.setFrame(window.frame.insetBy(dx: -thickness, dy: -thickness), display: false)
            let view = TilingBorderView(frame: CGRect(origin: .zero, size: border.frame.size))
            view.color = NSColor(preferences.highlightColor.color)
            view.glow = preferences.highlight == .glow
            view.thickness = thickness
            border.contentView = view
            border.order(.above, relativeTo: Int(window.id))
            borders[window.reference] = border
        }
        dimmers.forEach { $0.orderOut(nil) }; dimmers.removeAll()
        grips.forEach { $0.orderOut(nil) }; grips.removeAll()
        if preferences.quickActions {
            for assignment in assignments.values {
                for stack in assignment.stacks {
                    guard let reference = stack.first, let window = windows.first(where: { $0.reference == reference }) else { continue }
                    let width = min(100, CGFloat(max(1, stack.count)) * 14)
                    let grip = panel(frame: CGRect(x: window.frame.midX - width / 2, y: window.frame.maxY - 5, width: width, height: 4))
                    grip.contentView = NSHostingView(rootView: HStack(spacing: 2) {
                        ForEach(0..<min(7, stack.count), id: \.self) { index in
                            Capsule().fill(stack.count > 1 ? Color.orange.opacity(index == 0 ? 1 : 0.5) : preferences.highlightColor.color.opacity(0.6))
                        }
                    })
                    grip.order(.above, relativeTo: Int(window.id)); grips.append(grip)
                }
            }
        }
        if preferences.noPeek, let active {
            let visibleInfo = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
            let activeFrames = visibleInfo.compactMap { item -> CGRect? in
                guard (item[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value == active.pid,
                      let number = item[kCGWindowNumber as String] as? NSNumber,
                      number.uint32Value == active.id || !windows.contains(where: { $0.id == number.uint32Value }),
                      let bounds = item[kCGWindowBounds as String] as? [String: Any], let rect = CGRect(dictionaryRepresentation: bounds as CFDictionary) else { return nil }
                let top = NSScreen.screens.first?.frame.maxY ?? 0
                return CGRect(x: rect.minX, y: top - rect.maxY, width: rect.width, height: rect.height)
            }
            for screen in NSScreen.screens {
                let dim = panel(frame: screen.visibleFrame)
                let holes = activeFrames.compactMap { frame -> CGRect? in
                    let cut = frame.intersection(screen.visibleFrame)
                    return cut.isNull ? nil : cut.offsetBy(dx: -screen.visibleFrame.minX, dy: -screen.visibleFrame.minY)
                }
                let bounds = CGRect(origin: .zero, size: screen.visibleFrame.size)
                let container = NSView(frame: bounds)
                if preferences.blurInactive {
                    let effect = NSVisualEffectView(frame: bounds)
                    effect.material = .underWindowBackground; effect.blendingMode = .behindWindow; effect.state = .active
                    effect.wantsLayer = true
                    let mask = CAShapeLayer(); let path = CGMutablePath(); path.addRect(bounds)
                    holes.forEach { path.addRoundedRect(in: $0, cornerWidth: 10, cornerHeight: 10) }
                    mask.path = path; mask.fillRule = .evenOdd; effect.layer?.mask = mask
                    container.addSubview(effect)
                }
                let view = TilingDimView(frame: bounds); view.holes = holes; view.amount = preferences.dimAmount
                container.addSubview(view); dim.contentView = container
                dim.level = .floating; dim.orderFrontRegardless(); dimmers.append(dim)
            }
        }
        if cleanSpace, let active, let screen = NSScreen.screens.first(where: { $0.frame.intersects(active.frame) }) {
            let backdrop = cleanPanel ?? panel(frame: screen.visibleFrame)
            backdrop.setFrame(screen.visibleFrame, display: false)
            let view = NSView(frame: CGRect(origin: .zero, size: screen.visibleFrame.size))
            view.wantsLayer = true
            let color: NSColor = switch preferences.cleanSpaceColor {
            case .graphite: NSColor(calibratedWhite: 0.13, alpha: 1)
            case .mist: NSColor(calibratedWhite: 0.92, alpha: 1)
            case .stone: NSColor(calibratedRed: 0.74, green: 0.72, blue: 0.67, alpha: 1)
            }
            view.layer?.backgroundColor = color.cgColor
            backdrop.contentView = view
            backdrop.order(.below, relativeTo: Int(active.id)); cleanPanel = backdrop
        } else { hideCleanSpace() }
    }

    func showQuickActions(window: WindowArranger.Window, controller: TilingController) {
        hideQuickActions()
        guard let screen = NSScreen.screens.first(where: { $0.frame.intersects(window.frame) }) else { return }
        let width = min(342, window.frame.width)
        let frame = CGRect(x: min(screen.visibleFrame.maxX - width, max(screen.visibleFrame.minX, window.frame.midX - width / 2)),
                           y: min(screen.visibleFrame.maxY - 42, window.frame.maxY - 40), width: width, height: 40)
        let panel = panel(frame: frame, interactive: true)
        let choice = controller.windowChoices.first { $0.id == window.reference }
        panel.contentView = NSHostingView(rootView: HStack(spacing: 10) {
            Button { controller.promote(reference: window.reference) } label: { Image(systemName: "rectangle.leadinghalf.filled") }.help("Make primary")
            Button { controller.focusWindow(reference: window.reference); controller.toggleFocus() } label: { Image(systemName: controller.focusActive ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right") }.help("Focus or restore")
            if NSScreen.screens.count > 1 {
                Button { controller.moveToNextDisplay(reference: window.reference) } label: { Image(systemName: "display.2") }.help("Move to next display")
            }
            Button { controller.floatWindow(reference: window.reference) } label: { Image(systemName: choice?.isFloating == true ? "rectangle.grid.1x2" : "rectangle.on.rectangle") }.help("Float or tile")
            if let choice, let tile = choice.tile, choice.stackCount > 1 {
                Divider().frame(height: 15)
                Button { controller.cycleStack(tile: tile, displayID: choice.displayID, forward: false) } label: { Image(systemName: "chevron.left") }.help("Previous in stack")
                Text("\(choice.stackCount)").font(.system(size: 11)).monospacedDigit()
                Button { controller.cycleStack(tile: tile, displayID: choice.displayID) } label: { Image(systemName: "chevron.right") }.help("Next in stack")
            }
        }.buttonStyle(.plain).font(.system(size: 13)).padding(.horizontal, 13).padding(.vertical, 10)
            .frame(maxWidth: .infinity).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10)))
        panel.level = .floating; panel.orderFrontRegardless(); quickPanel = panel
    }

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

private final class TilingBorderView: NSView {
    var color = NSColor.controlAccentColor
    var glow = false
    var thickness = 3.0
    override func draw(_ dirtyRect: NSRect) {
        let path = NSBezierPath(roundedRect: bounds.insetBy(dx: thickness / 2, dy: thickness / 2), xRadius: 10, yRadius: 10)
        if glow { let shadow = NSShadow(); shadow.shadowColor = color.withAlphaComponent(0.8); shadow.shadowBlurRadius = 6; shadow.set() }
        color.setStroke(); path.lineWidth = thickness; path.stroke()
    }
}

private final class TilingDimView: NSView {
    var holes: [CGRect] = []
    var amount = 0.5
    override func draw(_ dirtyRect: NSRect) {
        let path = NSBezierPath(rect: bounds)
        for hole in holes { path.append(NSBezierPath(roundedRect: hole, xRadius: 10, yRadius: 10)) }
        path.windingRule = .evenOdd
        NSColor.black.withAlphaComponent(amount).setFill(); path.fill()
    }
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
            HStack { Text("Your windows").font(.system(size: 20, weight: .semibold)); Spacer(); Text("Release ⌥ to switch · Esc to cancel").font(.system(size: 11)).foregroundStyle(.secondary) }
            ScrollView {
                ForEach(DisplayChoice.current()) { display in
                    let windows = state.windows.filter { $0.displayID == display.id }
                    if !windows.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            Text(display.name).font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary)
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150))], spacing: 10) {
                                ForEach(windows) { window in
                                    Button { state.select(window.id) } label: {
                                        VStack(spacing: 10) {
                                            Image(nsImage: NSWorkspace.shared.icon(forFile: window.path)).resizable().frame(width: 42, height: 42)
                                            Text(window.name).font(.system(size: 12, weight: .medium)).lineLimit(1)
                                            Text(window.tile.map { "Tile \($0 + 1)" } ?? "Floating").font(.system(size: 10)).foregroundStyle(.secondary)
                                        }.frame(maxWidth: .infinity).padding(16)
                                            .background(state.selected == window.id ? Design.accent.opacity(0.16) : Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 12))
                                            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(state.selected == window.id ? Design.accent : .clear, lineWidth: 2))
                                    }.buttonStyle(.plain)
                                }
                            }
                        }.padding(.bottom, 18)
                    }
                }
            }
        }.padding(24).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20))
    }
}
