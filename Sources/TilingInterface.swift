import SwiftUI
import AppKit

// MARK: Map

/// Every connected display where it really sits, with the windows it holds.
struct TilingDeskMap: View {
    @Bindable var model: AppModel
    var padding: CGFloat = 16

    var body: some View {
        GeometryReader { geometry in
            let bounds = model.displays.map(\.frame).reduce(CGRect.null) { $0.union($1) }
            if !bounds.isNull, bounds.width > 0, bounds.height > 0 {
                let room = CGSize(width: max(1, geometry.size.width - padding * 2), height: max(1, geometry.size.height - padding * 2))
                let scale = min(room.width / bounds.width, room.height / bounds.height)
                let origin = CGPoint(x: (geometry.size.width - bounds.width * scale) / 2, y: (geometry.size.height - bounds.height * scale) / 2)
                ForEach(model.displays) { display in
                    let size = CGSize(width: display.frame.width * scale - 6, height: display.frame.height * scale - 6)
                    TilingScreen(display: display, settings: model.tiling.settings(for: display.id), windows: model.tiling.windows(for: display.id),
                                 selected: display.id == model.targetDisplay, size: size) { model.targetDisplay = display.id }
                        .position(x: origin.x + (display.frame.midX - bounds.minX) * scale, y: origin.y + (bounds.maxY - display.frame.midY) * scale)
                }
            }
        }
        .background { DotGrid() }
    }
}

/// The dotted surface behind every desk map.
struct DotGrid: View {
    var body: some View {
        Canvas { context, size in
            for x in stride(from: 8.0, to: size.width, by: 16) {
                for y in stride(from: 8.0, to: size.height, by: 16) {
                    context.fill(Path(ellipseIn: CGRect(x: x, y: y, width: 1.4, height: 1.4)), with: .color(.white.opacity(0.07)))
                }
            }
        }.background(Color(white: 0.022)).clipShape(RoundedRectangle(cornerRadius: 10))
    }
}

private struct TilingScreen: View {
    let display: DisplayChoice
    let settings: TilingScreenSettings
    let windows: [TiledWindowChoice]
    let selected: Bool
    let size: CGSize
    let select: () -> Void

    var body: some View {
        // The gap is drawn at a fixed size; real spacing is invisible this small.
        let canvas = CGRect(origin: .zero, size: display.visibleFrame.size)
        let frames = TilingGeometry.frames(in: canvas, settings: TilingScreenSettings(layout: settings.layout, capacity: settings.capacity, gap: 0, mainShare: settings.mainShare), count: settings.capacity)
        let inner = CGSize(width: max(1, size.width - 4), height: max(1, size.height - 4))
        Button(action: select) {
            ZStack {
                RoundedRectangle(cornerRadius: 6).fill(Design.canvas)
                RoundedRectangle(cornerRadius: 6).strokeBorder(selected ? Design.accent : Color.white.opacity(0.22))
                ForEach(frames.indices, id: \.self) { index in
                    let rect = CGRect(x: frames[index].minX / canvas.width * inner.width, y: (1 - frames[index].maxY / canvas.height) * inner.height,
                                      width: frames[index].width / canvas.width * inner.width, height: frames[index].height / canvas.height * inner.height)
                    let members = windows.filter { $0.tile == index }
                    let icon = min(24, min(rect.width, rect.height) * 0.55)
                    RoundedRectangle(cornerRadius: 4).fill(Design.field)
                        .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Color.white.opacity(selected && index == 0 ? 0.42 : 0.15)))
                        .overlay { if let front = members.first { AppIcon(path: front.path, size: icon) } }
                        .overlay(alignment: .topTrailing) {
                            if members.count > 1, min(rect.width, rect.height) > 36 { Text("\(members.count)").font(.system(size: 9.5, weight: .medium)).foregroundStyle(Design.muted).padding(.horizontal, 4).padding(.vertical, 2) }
                        }
                        .frame(width: max(1, rect.width - 3), height: max(1, rect.height - 3))
                        .position(x: rect.midX + 2, y: rect.midY + 2)
                }
            }.frame(width: max(1, size.width), height: max(1, size.height)).contentShape(Rectangle())
        }.buttonStyle(.plain).help(display.name)
            .accessibilityLabel("\(display.name), \(settings.layout.title) layout, \(windows.filter { !$0.isFloating }.count) tiled windows")
            .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

struct TilingGlyph: View {
    var layout: TilingLayout
    var selected = false
    var body: some View {
        let size = CGSize(width: 22, height: 14)
        let canvas = CGRect(x: 0, y: 0, width: 1920, height: 1080)
        let count = layout == .grid ? 4 : (layout == .rows ? 2 : 3)
        let frames = TilingGeometry.frames(in: canvas, settings: TilingScreenSettings(layout: layout, capacity: count, gap: 0, mainShare: layout == .columns ? 1.0 / 3 : (layout == .side ? 0.6 : 0.5)), count: count)
        ZStack {
            ForEach(frames.indices, id: \.self) { index in
                RoundedRectangle(cornerRadius: 1.5).fill(selected ? Design.text : Design.dim)
                    .frame(width: max(1, frames[index].width / canvas.width * size.width - 1.4), height: max(1, frames[index].height / canvas.height * size.height - 1.4))
                    .position(x: frames[index].midX / canvas.width * size.width, y: (1 - frames[index].midY / canvas.height) * size.height)
            }
        }.frame(width: size.width, height: size.height).accessibilityHidden(true)
    }
}

/// Layout and count for one display, shared by the panel and the Windows page.
@MainActor struct TilingScreenControls {
    let model: AppModel
    var settings: TilingScreenSettings { model.tiling.settings(for: model.targetDisplay) }
    private var frame: CGRect { model.displays.first { $0.id == model.targetDisplay }?.visibleFrame ?? CGRect(x: 0, y: 0, width: 1512, height: 982) }

    func binding<Value>(_ key: WritableKeyPath<TilingScreenSettings, Value>) -> Binding<Value> {
        Binding(get: { settings[keyPath: key] }, set: { value in
            var settings = self.settings
            settings[keyPath: key] = value
            model.tiling.updateSettings(settings, for: model.targetDisplay)
        })
    }
    var layout: some View {
        Segments(title: "Layout", options: TilingLayout.allCases.map { ($0, $0.title) }, selection: binding(\.layout)) { TilingGlyph(layout: $0, selected: $1) }
    }
    var capacity: some View {
        Segments("Windows on this display", options: (1...TilingGeometry.maxCapacity(in: frame, layout: settings.layout)).map { ($0, "\($0)") }, selection: binding(\.capacity))
    }
}

// MARK: Windows page

struct TilingSettingsView: View {
    @Bindable var model: AppModel
    @ViewState private var showWindows = false
    @ViewState private var showFloating = false
    @ViewState private var showSizes = false
    private var controller: TilingController { model.tiling }
    private var controls: TilingScreenControls { TilingScreenControls(model: model) }
    private var display: DisplayChoice? { model.displays.first { $0.id == model.targetDisplay } }
    private var windows: [TiledWindowChoice] { controller.windows(for: model.targetDisplay) }

    var body: some View {
        TilingDeskMap(model: model).frame(height: 188)
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 9) {
                Text(display?.name ?? "Display disconnected").font(.system(size: 13, weight: .medium))
                if let desktop = controller.desktopCatalog?.currentDesktop(for: model.targetDisplay) {
                    Text("Desktop \(desktop.ordinal)").font(.system(size: 13)).foregroundStyle(Design.muted)
                }
                Spacer()
                Button("Undo") { controller.undo() }.buttonStyle(QuietButtonStyle()).disabled(!controller.canUndo)
                Button("Retile") { controller.tileNow(displayID: model.targetDisplay) }.buttonStyle(QuietButtonStyle())
            }.padding(.leading, 2)
            SettingsGroup {
                SettingRow(title: "Layout") { controls.layout }
                SettingRow(title: "Windows") { controls.capacity }
                SettingRow(title: "Main window") { Segments("Main window", options: shares, selection: controls.binding(\.mainShare)) }
                SettingRow(title: "Spacing") {
                    HStack(spacing: 12) {
                        Text("\(Int(controls.settings.gap)) pt").font(.system(size: 12.5)).monospacedDigit().foregroundStyle(Design.muted)
                        Slider(value: spacing, in: 0...32).controlSize(.small).frame(width: 170).accessibilityLabel("Spacing").accessibilityValue("\(Int(controls.settings.gap)) points")
                    }
                }
                ExpandingRow(title: "Windows here", value: windows.isEmpty ? "None" : "\(windows.count)", isExpanded: $showWindows) {
                    TilingWindowsList(controller: controller, displayID: model.targetDisplay)
                }
            }
            FootNote(controller.status)
        }
        SettingsSection("All displays") {
            SettingsGroup {
                SettingRow(title: "New windows") {
                    SelectMenu(title: "New windows", options: [.init(value: TilingNewWindows.joinTiling, name: "Join the layout"), .init(value: .float, name: "Stay floating")], selection: preference(\.newWindows))
                }
                SettingRow(title: "When a layout is full") {
                    SelectMenu(title: "When a layout is full", options: [.init(value: true, name: "Stack in the active tile"), .init(value: false, name: "Stay floating")], selection: preference(\.stackOverflow))
                }
                SettingRow(title: "Moving to a full display") {
                    SelectMenu(title: "Moving to a full display", options: [.init(value: TilingCrossDisplayOverflow.swap, name: "Swap places"), .init(value: .stack, name: "Stack")], selection: preference(\.crossDisplayOverflow))
                }
                ExpandingRow(title: "Floating apps", value: controller.preferences.excludedApps.isEmpty ? "None" : "\(controller.preferences.excludedApps.count)", isExpanded: $showFloating) { floatingApps }
                if !controller.learnedSizes.isEmpty {
                    ExpandingRow(title: "Learned minimum sizes", value: "\(controller.learnedSizes.count)", isExpanded: $showSizes) { learnedSizes }
                }
            }
        }
    }

    private var shares: [(value: Double, name: String)] {
        let standard: [(value: Double, name: String)] = [(0.5, "Half"), (0.6, "60%"), (2.0 / 3.0, "Two-thirds")]
        let current = controls.settings.mainShare
        return standard.contains { $0.value == current } ? standard : standard + [(current, "\(Int((current * 100).rounded()))%")]
    }
    /// Whole points only, without the tick marks a stepped slider draws.
    private var spacing: Binding<Double> {
        let gap = controls.binding(\.gap)
        return Binding(get: { gap.wrappedValue }, set: { if $0.rounded() != gap.wrappedValue { gap.wrappedValue = $0.rounded() } })
    }
    private func preference<Value>(_ key: WritableKeyPath<TilingPreferences, Value>) -> Binding<Value> {
        Binding(get: { controller.preferences[keyPath: key] }, set: { controller.preferences[keyPath: key] = $0 })
    }
    private var floatingApps: some View {
        VStack(spacing: 0) {
            ForEach(controller.preferences.excludedApps, id: \.self) { path in
                HStack(spacing: 10) {
                    AppIcon(path: path)
                    Text(URL(fileURLWithPath: path).deletingPathExtension().lastPathComponent).font(.system(size: 13))
                    Spacer()
                    Button("Tile again") { controller.toggleApp(path: path) }.buttonStyle(QuietButtonStyle())
                }.padding(.horizontal, 14).frame(height: 40)
            }
            if controller.preferences.excludedApps.isEmpty {
                Text("Turn off “Tile” for an app in the menu-bar panel to keep it floating.").font(.system(size: 12)).foregroundStyle(Design.muted).frame(maxWidth: .infinity, alignment: .leading).padding(14)
            }
        }
    }
    private var learnedSizes: some View {
        VStack(spacing: 0) {
            ForEach(controller.learnedSizes) { item in
                HStack(spacing: 10) {
                    AppIcon(path: item.path)
                    Text(item.name).font(.system(size: 13))
                    Spacer()
                    Text("\(Int(item.size.width)) × \(Int(item.size.height))").font(.system(size: 12)).monospacedDigit().foregroundStyle(Design.muted)
                    Button("Forget") { controller.forgetMinimums(path: item.path) }.buttonStyle(QuietButtonStyle())
                }.padding(.horizontal, 14).frame(height: 40)
            }
            HStack {
                Text("Forget a size after an app changes, then retile.").font(.system(size: 12)).foregroundStyle(Design.muted)
                Spacer()
                if controller.learnedSizes.count > 1 { Button("Forget all") { controller.forgetMinimums() }.buttonStyle(QuietButtonStyle()) }
            }.padding(.horizontal, 14).padding(.vertical, 8)
        }
    }
}

struct TilingWindowsList: View {
    @Bindable var controller: TilingController
    var displayID: String
    var body: some View {
        let windows = controller.windows(for: displayID)
        VStack(spacing: 0) {
            if windows.isEmpty {
                Text("Open a window on this display to manage it here.").font(.system(size: 12)).foregroundStyle(Design.muted).frame(maxWidth: .infinity, alignment: .leading).padding(14)
            }
            ForEach(windows) { window in
                HStack(spacing: 4) {
                    Button { controller.focusWindow(reference: window.id) } label: {
                        HStack(spacing: 10) {
                            AppIcon(path: window.path)
                            Text(window.name).font(.system(size: 13)).lineLimit(1)
                            Spacer(minLength: 8)
                            Text(window.isFloating ? "Floating" : "Tile \((window.tile ?? 0) + 1)\(window.stackCount > 1 ? " · \(window.stackCount) stacked" : "")")
                                .font(.system(size: 12)).foregroundStyle(Design.muted)
                        }
                    }.buttonStyle(RowButtonStyle(height: 34)).accessibilityHint("Brings this window to the front")
                    ActionsMenu(title: "Actions for \(window.name)") {
                        if let tile = window.tile, window.stackCount > 1 {
                            Button("Show next in stack") { controller.cycleStack(tile: tile, displayID: displayID, forward: true) }
                        }
                        Button("Make main window") { controller.promote(reference: window.id) }.disabled(window.isFloating)
                        Button("Move to next display") { controller.moveToNextDisplay(reference: window.id) }
                        if window.isFloating {
                            Button("Add to tiling") { controller.addWindowToTiling(reference: window.id) }.disabled(controller.preferences.excludedApps.contains(window.path))
                        } else {
                            Button("Float window") { controller.floatWindow(reference: window.id) }
                        }
                        if controller.preferences.excludedApps.contains(window.path) { Button("Tile this app") { controller.toggleApp(path: window.path) } }
                        Divider()
                        Button("Close window") { controller.closeWindow(reference: window.id) }
                    }
                }.padding(.horizontal, 5)
            }
        }.padding(.vertical, windows.isEmpty ? 0 : 5)
    }
}

// MARK: Shortcuts

struct TilingShortcutGuide: View {
    @Bindable var controller: TilingController
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(controller.shortcutPreferences.bindings) { binding in
                HStack(spacing: 8) {
                    Text(binding.command.title).font(.system(size: 13))
                    Spacer(minLength: 8)
                    TilingShortcutRecorder(shortcut: binding.shortcut, changed: { controller.setShortcut($0, for: binding.command) },
                                           recordingChanged: { controller.setShortcutRecording($0) }).frame(width: 130, height: 24)
                        .accessibilityLabel("Shortcut for \(binding.command.title)")
                    ActionsMenu(title: "Options for \(binding.command.title)") {
                        Button("Turn off") { controller.setShortcut(nil, for: binding.command) }
                        Button("Use default") { controller.setShortcut(TilingShortcutBinding.defaults.first { $0.command == binding.command }?.shortcut, for: binding.command) }
                    }
                }.padding(.leading, 14).padding(.trailing, 6).frame(height: 32)
            }
            FootNote("Click a shortcut, then press your keys. Escape cancels; Delete turns it off. ⌘-drag a tiled window to swap places.").padding(.horizontal, 12).padding(.vertical, 10)
        }.padding(.top, 5)
    }
}

// The recorder receives keys only while this native button has keyboard focus.
// It does not install an event monitor or inspect typing in other applications.
private struct TilingShortcutRecorder: NSViewRepresentable {
    let shortcut: TilingShortcut?
    var changed: (TilingShortcut?) -> Void
    var recordingChanged: (Bool) -> Void
    func makeNSView(context: Context) -> ShortcutButton {
        let button = ShortcutButton()
        button.isBordered = false
        button.wantsLayer = true
        button.layer?.cornerRadius = 6
        button.layer?.backgroundColor = NSColor(white: 0.075, alpha: 1).cgColor
        button.font = .systemFont(ofSize: 12)
        button.target = button
        button.action = #selector(ShortcutButton.record)
        return button
    }
    func updateNSView(_ button: ShortcutButton, context: Context) {
        button.normalTitle = shortcut?.title ?? "Off"
        button.changed = changed
        button.recordingChanged = recordingChanged
        if !button.recording { button.title = button.normalTitle }
    }
    static func dismantleNSView(_ button: ShortcutButton, coordinator: ()) { button.finish() }
    final class ShortcutButton: NSButton {
        var normalTitle = "Off"
        var recording = false
        var changed: ((TilingShortcut?) -> Void)?
        var recordingChanged: ((Bool) -> Void)?
        override var acceptsFirstResponder: Bool { true }
        @objc func record() {
            guard !recording, window?.makeFirstResponder(self) == true else { return }
            recording = true
            recordingChanged?(true)
            title = "Press shortcut…"
        }
        override func keyDown(with event: NSEvent) {
            guard recording else { super.keyDown(with: event); return }
            if event.keyCode == 53 { finish(); return }
            if event.keyCode == 51 || event.keyCode == 117 { changed?(nil); finish(); return }
            changed?(TilingShortcut(keyCode: UInt32(event.keyCode), flags: event.modifierFlags))
            finish()
        }
        override func resignFirstResponder() -> Bool { finish(); return super.resignFirstResponder() }
        func finish() {
            guard recording else { return }
            recording = false
            title = normalTitle
            recordingChanged?(false)
        }
    }
}

// MARK: Desks page

struct TilingDesksView: View {
    @Bindable var controller: TilingController
    @ViewState private var opened: Set<String> = []
    init(controller: TilingController, opened: Set<String> = []) { self.controller = controller; _opened = ViewState(initialValue: opened) }

    var body: some View {
        if let desk = controller.currentDesk { current(desk) } else {
            SettingsGroup {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Getting to know this desk").font(.system(size: 13, weight: .medium))
                    Text("DeskWisp notes where your windows are a few seconds after you stop moving them.").font(.system(size: 12)).foregroundStyle(Design.muted).fixedSize(horizontal: false, vertical: true)
                }.frame(maxWidth: .infinity, alignment: .leading).padding(14)
            }
        }
        if !controller.otherDesks.isEmpty {
            SettingsSection(controller.otherDesks.count == 1 ? "Other desk" : "Other desks") {
                SettingsGroup {
                    ForEach(controller.otherDesks) { desk in
                        ExpandingRow(title: controller.title(of: desk), value: desk.summary, isExpanded: opened(desk.id)) {
                            VStack(alignment: .leading, spacing: 0) {
                                TilingDeskOverview(desk: desk).padding(14)
                                hairline
                                options(desk, inline: true)
                                hairline
                                HStack {
                                    Text("DeskWisp learns it again if these displays connect.").font(.system(size: 12)).foregroundStyle(Design.muted)
                                    Spacer()
                                    Button("Forget desk") { controller.forgetDesk(desk.id) }.buttonStyle(QuietButtonStyle())
                                }.padding(.leading, 14).padding(.trailing, 8).padding(.vertical, 8)
                            }
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder private func current(_ desk: TilingDesk) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 9) {
                Text(controller.title(of: desk)).font(.system(size: 13, weight: .medium))
                Text(desk.summary).font(.system(size: 13)).foregroundStyle(Design.muted)
                Spacer()
                if controller.deskProgress?.placing == true { StatusLabel("Restoring", .neutral) } else { StatusLabel("Here now", .good) }
            }.padding(.horizontal, 2)
            TilingDeskOverview(desk: desk).padding(18).frame(maxWidth: .infinity).background { DotGrid() }
            FootNote("Kept up to date as you work. There is nothing to capture.")
        }
        SettingsGroup {
            options(desk)
            SettingRow(title: "Last restored") { Text(lastRestored(desk)).font(.system(size: 12.5)).monospacedDigit().foregroundStyle(Design.muted) }
        }
    }
    @ViewBuilder private func options(_ desk: TilingDesk, inline: Bool = false) -> some View {
        SettingRow(title: "Restore when these displays connect", note: "Visible desktops go back at once, the others as you switch to them.") {
            Switch("Restore when these displays connect", isOn: option(desk, \.restores))
        }
        if inline { hairline }
        SettingRow(title: "Open apps that aren’t running") {
            Switch("Open apps that aren’t running", isOn: option(desk, \.opensApps)).disabled(!desk.restores)
        }
    }
    private var hairline: some View { Rectangle().fill(Design.edge).frame(height: 1) }
    private func option(_ desk: TilingDesk, _ key: WritableKeyPath<TilingDesk, Bool>) -> Binding<Bool> {
        Binding(get: { controller.deskStore[desk.id]?[keyPath: key] ?? false }, set: { value in controller.updateDesk(desk.id) { $0[keyPath: key] = value } })
    }
    private func opened(_ id: String) -> Binding<Bool> {
        Binding(get: { opened.contains(id) }, set: { if $0 { opened.insert(id) } else { opened.remove(id) } })
    }
    private func lastRestored(_ desk: TilingDesk) -> String {
        guard let last = desk.lastRestored else { return "Not yet" }
        let time = last.date.formatted(date: .omitted, time: .shortened)
        let day = Calendar.current.isDateInToday(last.date) ? "Today" : (Calendar.current.isDateInYesterday(last.date) ? "Yesterday" : last.date.formatted(.dateTime.day().month(.abbreviated)))
        return "\(day) \(time) · \(last.placed) of \(last.total) windows"
    }
}

/// Every desktop on every display, with each window where it was left.
struct TilingDeskOverview: View {
    let desk: TilingDesk
    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: 30) { ForEach(desk.displays) { display($0, wide: desk.displays.count == 1) } }
            VStack(alignment: .leading, spacing: 16) { ForEach(desk.displays) { display($0, wide: true) } }
        }.frame(maxWidth: .infinity)
    }
    private func display(_ display: TilingDeskDisplay, wide: Bool) -> some View {
        let portrait = display.aspect < 1
        let columns = wide ? (portrait ? 6 : 4) : (portrait || display.desktops.count > 3 ? 2 : 1)
        let size = portrait ? CGSize(width: max(56, 150 * display.aspect), height: 150) : CGSize(width: min(170, 74 * display.aspect), height: 74)
        return VStack(alignment: .leading, spacing: 8) {
            Text(display.builtIn ? "Built-in" : display.name).font(.system(size: 12)).foregroundStyle(Design.text).lineLimit(1).truncationMode(.middle)
                .frame(maxWidth: size.width * CGFloat(min(columns, max(1, display.desktops.count))), alignment: .leading)
            VStack(alignment: .leading, spacing: 8) {
                ForEach(Array(stride(from: 0, to: display.desktops.count, by: columns)), id: \.self) { start in
                    HStack(spacing: 10) {
                        ForEach(display.desktops[start..<min(start + columns, display.desktops.count)]) { TilingDeskThumbnail(desktop: $0, size: size) }
                    }
                }
            }
        }
    }
}

private struct TilingDeskThumbnail: View {
    let desktop: TilingDeskDesktop
    let size: CGSize
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 6).fill(Design.canvas)
            // Front of a stack last, so its icon is the one that shows.
            ForEach(Array(desktop.windows.enumerated().reversed()), id: \.offset) { _, window in
                let rect = CGRect(x: window.frame.x * size.width, y: (1 - window.frame.y - window.frame.height) * size.height,
                                  width: window.frame.width * size.width, height: window.frame.height * size.height).insetBy(dx: 1.5, dy: 1.5)
                RoundedRectangle(cornerRadius: 3.5).fill(Design.field)
                    .overlay(RoundedRectangle(cornerRadius: 3.5).strokeBorder(Color.white.opacity(0.16)))
                    .overlay { AppIcon(path: window.path, size: max(8, min(20, min(rect.width, rect.height) * 0.6))) }
                    .frame(width: max(4, rect.width), height: max(4, rect.height)).position(x: rect.midX, y: rect.midY)
            }
            if !desktop.visited { Text("Not visited yet").font(.system(size: 10)).foregroundStyle(Design.dim).multilineTextAlignment(.center).padding(4) }
        }
        .frame(width: size.width, height: size.height).clipShape(RoundedRectangle(cornerRadius: 6))
        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color.white.opacity(0.22)))
        .help("Desktop \(desktop.ordinal)").accessibilityElement(children: .ignore)
        .accessibilityLabel("Desktop \(desktop.ordinal), " + (desktop.visited ? "\(desktop.windows.count) \(desktop.windows.count == 1 ? "window" : "windows")" : "not visited yet"))
    }
}

// MARK: Menu-bar panel

// A bounded viewport keeps the header reachable when conditional rows arrive
// after the first window scan, or when the menu opens on a shorter display.
struct TilingPopoverViewport<Content: View>: View {
    let size: CGSize
    @ViewBuilder var content: Content
    var body: some View {
        ScrollView(.vertical) {
            content.fixedSize(horizontal: false, vertical: true)
        }
        .defaultScrollAnchor(.top)
        .scrollBounceBehavior(.basedOnSize)
        .frame(width: size.width, height: size.height, alignment: .top)
    }
}

struct TilingMenuView: View {
    @Bindable var model: AppModel
    var width: CGFloat = 340
    var onOpen: () -> Void
    private var controller: TilingController { model.tiling }
    private var controls: TilingScreenControls { TilingScreenControls(model: model) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            if !model.trusted { needsAccess } else {
                if !model.conflicts.isEmpty { notice("\(model.conflicts.joined(separator: " and ")) is running", "DeskWisp resumes when it quits, so one app controls your mouse.") }
                TilingDeskMap(model: model, padding: 12).frame(height: 138)
                if let progress = controller.deskProgress {
                    restoring(progress).padding(.top, 8)
                    if !progress.placing { line }
                }
                if controller.deskProgress?.placing != true {
                    HStack {
                        controls.layout
                        Spacer(minLength: 6)
                        controls.capacity
                    }.padding(.top, 8)
                    line
                    command("Retile", "arrow.clockwise", .retile) { controller.tileNow(displayID: model.targetDisplay) }
                    command(controller.focusActive ? "Leave Focus" : (controller.activeAppPath == nil ? "Focus" : "Focus \(controller.activeAppName)"), "arrow.up.left.and.arrow.down.right", .focus) { controller.toggleFocus() }
                    command("Undo last move", "arrow.uturn.backward", .undo) { controller.undo() }.disabled(!controller.canUndo)
                    command("Tab View", "square.stack", .tabView) { controller.showTabView() }
                    line
                    if let path = controller.activeAppPath {
                        HStack(spacing: 10) {
                            AppIcon(path: path, size: 17)
                            Text("Tile \(controller.activeAppName)").font(.system(size: 13)).lineLimit(1)
                            Spacer()
                            Switch("Tile \(controller.activeAppName)", isOn: Binding(get: { controller.activeAppIsTiled }, set: { _ in controller.toggleApp(path: path) }))
                        }.padding(.horizontal, 9).frame(height: 29)
                    }
                    HStack(spacing: 10) {
                        Image(systemName: "rectangle.split.2x1").font(.system(size: 12)).foregroundStyle(Design.muted).frame(width: 17)
                        Text("Automatic tiling").font(.system(size: 13))
                        Spacer()
                        Switch("Automatic tiling", isOn: Binding(get: { controller.preferences.enabled }, set: { controller.setEnabled($0) }))
                    }.padding(.horizontal, 9).frame(height: 29)
                }
            }
            line
            Button(action: onOpen) { row("Settings", symbol: "slider.horizontal.3") { hint("⌘,") } }.buttonStyle(RowButtonStyle()).keyboardShortcut(",")
            if model.trusted {
                Button { model.toggleActive() } label: { row(model.active ? "Pause everything" : "Start tools", symbol: model.active ? "pause" : "play") { EmptyView() } }.buttonStyle(RowButtonStyle())
            }
            Button { NSApp.terminate(nil) } label: { row("Quit DeskWisp", symbol: "power") { hint("⌘Q") } }.buttonStyle(RowButtonStyle())
        }.padding(8).frame(width: width).foregroundStyle(Design.text).tint(Design.accent).background(Design.canvas)
    }

    private var header: some View {
        HStack(spacing: 9) {
            WispIcon()
            Text(controller.deskDisplays.isEmpty ? "DeskWisp" : controller.currentDeskTitle).font(.system(size: 13, weight: .semibold)).lineLimit(1)
            if model.displays.count > 1 { Text("\(model.displays.count) displays").font(.system(size: 13)).foregroundStyle(Design.muted).lineLimit(1).layoutPriority(1) }
            Spacer()
            if !model.trusted || !model.conflicts.isEmpty { StatusLabel("Needs you", .warning) }
            else { StatusLabel(model.active ? "Active" : "Paused", model.active ? .good : .neutral) }
        }.padding(.horizontal, 9).frame(height: 34)
    }
    private func restoring(_ progress: TilingDeskProgress) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if progress.placing {
                ForEach(progress.rows) { item in
                    row(item.builtIn ? "Built-in" : item.name, symbol: item.builtIn ? "laptopcomputer" : "display") {
                        switch item.state {
                        case .next: Text("Next").font(.system(size: 12)).foregroundStyle(Design.muted)
                        case .restoring: HStack(spacing: 7) { Text("Restoring").font(.system(size: 12)).foregroundStyle(Design.muted); ProgressView().controlSize(.mini) }
                        case .done(let placed, let total): StatusLabel(placed == total ? "\(total) \(total == 1 ? "window" : "windows")" : "\(placed) of \(total)", placed == total ? .good : .neutral)
                        }
                    }.padding(.horizontal, 9).frame(height: 29)
                }
            }
            if progress.otherDesktops > 0 {
                Text(progress.otherDesktops == 1 ? "1 other desktop goes back in place when you switch to it." : "\(progress.otherDesktops) other desktops go back in place as you switch to them.")
                    .font(.system(size: 12)).foregroundStyle(Design.muted).fixedSize(horizontal: false, vertical: true).padding(.horizontal, 9).padding(.vertical, 6)
            }
            Button { controller.stopDeskRestore() } label: { row("Stop and leave as is", symbol: "xmark") { EmptyView() } }.buttonStyle(RowButtonStyle())
        }
    }
    private var needsAccess: some View {
        VStack(alignment: .leading, spacing: 10) {
            notice("Device Control is off", "Your mouse and windows work as normal until it is on.")
            Button("Set up access") { model.openPrivacy() }.buttonStyle(FilledButtonStyle(wide: true)).padding(.horizontal, 4)
        }
    }
    private func notice(_ title: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.system(size: 13, weight: .medium)).foregroundStyle(Design.warning)
            Text(detail).font(.system(size: 12)).foregroundStyle(Design.muted).fixedSize(horizontal: false, vertical: true)
        }.padding(.horizontal, 9).padding(.vertical, 6)
    }
    private var line: some View { Rectangle().fill(Design.edge).frame(height: 1).padding(.horizontal, 9).padding(.vertical, 7) }
    private func hint(_ keys: String) -> some View { Text(keys).font(.system(size: 12)).foregroundStyle(Design.dim) }
    private func row(_ title: String, symbol: String, @ViewBuilder trailing: () -> some View) -> some View {
        HStack(spacing: 10) {
            Image(systemName: symbol).font(.system(size: 12)).foregroundStyle(Design.muted).frame(width: 17)
            Text(title).font(.system(size: 13)).lineLimit(1)
            Spacer(minLength: 8)
            trailing()
        }
    }
    private func command(_ title: String, _ symbol: String, _ command: TilingCommand, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            row(title, symbol: symbol) { hint(controller.shortcutPreferences.bindings.first { $0.command == command }?.shortcut?.title ?? "") }
        }.buttonStyle(RowButtonStyle())
    }
}
