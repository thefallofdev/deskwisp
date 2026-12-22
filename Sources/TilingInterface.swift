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
        .background {
            Canvas { context, size in
                for x in stride(from: 8.0, to: size.width, by: 16) {
                    for y in stride(from: 8.0, to: size.height, by: 16) {
                        context.fill(Path(ellipseIn: CGRect(x: x, y: y, width: 1.4, height: 1.4)), with: .color(.white.opacity(0.07)))
                    }
                }
            }.background(Color(white: 0.022)).clipShape(RoundedRectangle(cornerRadius: 10))
        }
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

// MARK: Setups

struct TilingSetupsView: View {
    @Bindable var controller: TilingController
    var expandSavedDesktops = false
    @ViewState private var name = ""
    @ViewState private var pendingSaveName: String?
    @ViewState private var setupCountBeforeSave = 0
    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            if !controller.setups.isEmpty {
                SettingsSection("Saved") {
                    ForEach(controller.setups) { setup in TilingSetupRow(controller: controller, setup: setup, expanded: expandSavedDesktops) }
                    FootNote("Opening a setup restores the desktops you can see now. Switch to another desktop and open it again to restore that one." + legacyNote)
                }
            }
            SettingsSection("New setup") {
                SettingsGroup {
                    HStack(spacing: 10) {
                        TextField("Setup name", text: $name, prompt: Text("Setup name").foregroundStyle(Design.dim)).textFieldStyle(.plain).font(.system(size: 13)).onSubmit(save).disabled(controller.capturingSetup)
                        Button("Capture", action: save).buttonStyle(QuietButtonStyle()).disabled(controller.capturingSetup || trimmedName.isEmpty)
                    }.padding(.horizontal, 14).frame(height: 46)
                    if controller.capturingSetup { capture }
                }
                if !controller.capturingSetup { FootNote("Visit each desktop once while DeskWisp notes which windows are where. Nothing moves, and only apps and positions are saved.") }
            }
        }
        .onChange(of: controller.capturingSetup) { _, capturing in
            guard !capturing, let savedName = pendingSaveName else { return }
            if controller.setups.count > setupCountBeforeSave, controller.setups.contains(where: { $0.name == savedName }), trimmedName == savedName { name = "" }
            pendingSaveName = nil
        }
    }
    private var capture: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 9) {
                ProgressView().controlSize(.small)
                Text("Visit each desktop").font(.system(size: 13, weight: .medium))
                Spacer()
                Button("Cancel") { controller.cancelSetupCapture() }.buttonStyle(QuietButtonStyle())
            }
            ForEach(Array((controller.setupCaptureProgress.isEmpty ? [controller.status] : controller.setupCaptureProgress).enumerated()), id: \.offset) { _, line in
                Text(line).font(.system(size: 12)).foregroundStyle(Design.muted).fixedSize(horizontal: false, vertical: true)
            }
            Text("You can close this window. The setup is saved once every desktop has been visited.").font(.system(size: 12)).foregroundStyle(Design.dim).fixedSize(horizontal: false, vertical: true)
        }.padding(14)
    }
    private var legacyNote: String {
        controller.setups.contains { $0.displays.contains { $0.desktops == nil } } ? " Setups from older versions can hide other apps; Undo brings them back." : ""
    }
    private func save() {
        guard !controller.capturingSetup, !trimmedName.isEmpty else { return }
        pendingSaveName = trimmedName
        setupCountBeforeSave = controller.setups.count
        controller.saveSetup(name: name)
    }
}

private struct TilingSetupRow: View {
    @Bindable var controller: TilingController
    let setup: TilingSetup
    @ViewState private var renaming = false
    @ViewState private var newName = ""
    @ViewState private var showDesktops = false
    init(controller: TilingController, setup: TilingSetup, expanded: Bool = false) {
        self.controller = controller
        self.setup = setup
        _showDesktops = ViewState(initialValue: expanded)
    }
    var body: some View {
        SettingsGroup {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    if renaming {
                        TextField("Name", text: $newName).textFieldStyle(.plain).font(.system(size: 13, weight: .medium)).onSubmit(rename).disabled(controller.capturingSetup)
                    } else {
                        Text(setup.name).font(.system(size: 13, weight: .medium))
                    }
                    Text(summary).font(.system(size: 12)).foregroundStyle(Design.muted).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                if renaming {
                    Button("Save", action: rename).buttonStyle(QuietButtonStyle())
                } else {
                    Button("Open") { controller.activateSetup(id: setup.id) }.buttonStyle(QuietButtonStyle())
                    ActionsMenu(title: "Actions for \(setup.name)") {
                        Button("Capture again") { controller.updateSetup(id: setup.id) }
                        Button("Rename…") { newName = setup.name; renaming = true }
                        Divider()
                        Button("Delete setup", role: .destructive) { controller.deleteSetup(id: setup.id) }
                    }
                }
            }.padding(.leading, 14).padding(.trailing, 8).padding(.vertical, 8).disabled(controller.capturingSetup)
            ExpandingRow(title: "Desktops", isExpanded: $showDesktops) {
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(Array(controller.setupCoverage(for: setup).enumerated()), id: \.offset) { _, line in
                        Text(line).font(.system(size: 12)).foregroundStyle(Design.muted).fixedSize(horizontal: false, vertical: true)
                    }
                    savedDesktops
                }.frame(maxWidth: .infinity, alignment: .leading).padding(14)
            }
        }
    }
    private var summary: String {
        let apps = "\(setup.appCount) \(setup.appCount == 1 ? "app" : "apps")"
        if setup.displays.allSatisfy({ $0.desktops == nil }) { return "\(apps) · Visible desktops only" }
        guard setup.verifiedDesktopCount > 0 else { return "Needs capturing again" }
        return "\(apps) · \(setup.verifiedDesktopCount) \(setup.verifiedDesktopCount == 1 ? "desktop" : "desktops") · \(setup.windowCount) \(setup.windowCount == 1 ? "window" : "windows")" +
            (setup.needsDesktopVerification ? " · Some need capturing again" : "")
    }
    private var savedDesktops: some View {
        VStack(alignment: .leading, spacing: 13) {
            ForEach(setup.displays) { display in
                VStack(alignment: .leading, spacing: 7) {
                    Text(display.name).font(.system(size: 12, weight: .medium))
                    if let desktops = display.desktops {
                        ForEach(desktops) { desktop in
                            VStack(alignment: .leading, spacing: 4) {
                                HStack(alignment: .firstTextBaseline) {
                                    Text("Desktop \(desktop.ordinal)").font(.system(size: 12, weight: .medium))
                                    Spacer(minLength: 8)
                                    if desktop.verifiedVisibleCapture {
                                        let appCount = Set(desktop.tiles.flatMap { $0 }).count
                                        Text("\(appCount) \(appCount == 1 ? "app" : "apps") · \(desktop.windowCount) \(desktop.windowCount == 1 ? "window" : "windows")")
                                            .font(.system(size: 12)).foregroundStyle(Design.muted)
                                    } else {
                                        Text("Needs capturing again").font(.system(size: 12, weight: .medium)).foregroundStyle(Design.muted)
                                    }
                                }
                                Text(desktop.verifiedVisibleCapture ? appsDescription(desktop.tiles) : "Visit this desktop while capturing.")
                                    .font(.system(size: 12)).foregroundStyle(Design.muted)
                                    .fixedSize(horizontal: false, vertical: true)
                            }.padding(.leading, 12)
                        }
                    } else {
                        Text("Visible desktop only").font(.system(size: 12)).foregroundStyle(Design.muted)
                        Text(appsDescription(display.tiles)).font(.system(size: 12)).foregroundStyle(Design.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }
    private func appsDescription(_ tiles: [[String]]) -> String {
        let windows = Dictionary(grouping: tiles.flatMap { $0 }, by: { $0 })
        guard !windows.isEmpty else { return "No tiled windows on this desktop." }
        return windows.keys.sorted { $0.localizedStandardCompare($1) == .orderedAscending }.map { path in
            let name = URL(fileURLWithPath: path).deletingPathExtension().lastPathComponent
            let count = windows[path]?.count ?? 0
            return count > 1 ? "\(name) (\(count) windows)" : name
        }.joined(separator: ", ")
    }
    private func rename() {
        guard !controller.capturingSetup else { return }
        controller.renameSetup(id: setup.id, name: newName); renaming = false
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
                if !controller.setups.isEmpty {
                    Menu {
                        ForEach(controller.setups) { setup in Button(setup.name) { controller.activateSetup(id: setup.id) } }
                    } label: { row("Open setup", symbol: "display") { Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold)).foregroundStyle(Design.dim) } }
                        .menuStyle(.button).buttonStyle(RowButtonStyle()).menuIndicator(.hidden).disabled(controller.capturingSetup)
                }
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
            Text(model.displays.count > 1 ? "\(model.displays.count) displays" : (model.displays.first?.name ?? "DeskWisp")).font(.system(size: 13, weight: .semibold)).lineLimit(1)
            Spacer()
            if !model.trusted || !model.conflicts.isEmpty { StatusLabel("Needs you", .warning) }
            else { StatusLabel(model.active ? "Active" : "Paused", model.active ? .good : .neutral) }
        }.padding(.horizontal, 9).frame(height: 34)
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
