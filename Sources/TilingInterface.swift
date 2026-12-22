import SwiftUI
import AppKit

struct TilingDisplaySelector: View {
    @Bindable var model: AppModel
    var body: some View {
        Card {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("DISPLAY").font(.system(size: 9, weight: .semibold)).tracking(0.8).foregroundStyle(.secondary)
                    Picker("Target display", selection: $model.targetDisplay) {
                        if !model.displays.contains(where: { $0.id == model.targetDisplay }) { Text("Display disconnected").tag(model.targetDisplay) }
                        ForEach(model.displays) { display in Text(display.label).tag(display.id) }
                    }.labelsHidden().frame(maxWidth: 330)
                }
                Button { model.identifyDisplays() } label: { Image(systemName: "display.2") }
                    .buttonStyle(.plain).foregroundStyle(.secondary).help("Identify displays").accessibilityLabel("Identify displays")
                Spacer(minLength: 4)
                VStack(alignment: .trailing, spacing: 6) {
                    HStack(spacing: 9) {
                        Text("Automatic tiling").font(.system(size: 12, weight: .medium))
                        Toggle("Automatic tiling", isOn: Binding(get: { model.tiling.preferences.enabled }, set: { model.tiling.setEnabled($0) }))
                            .labelsHidden().toggleStyle(.switch).controlSize(.small)
                    }
                    if model.tiling.preferences.enabled && !model.active {
                        Button("Start tools to resume") { model.toggleActive() }
                            .buttonStyle(.plain).font(.system(size: 10)).foregroundStyle(Design.accent)
                    } else {
                        Text(model.tiling.preferences.newWindows == .float ? "New windows stay floating." : "New windows join tiling.")
                            .font(.system(size: 10)).foregroundStyle(.secondary)
                    }
                }
            }.padding(16)
        }
    }
}

struct TilingSettingsView: View {
    @Bindable var model: AppModel
    @ViewState private var showAppearance = false
    @ViewState private var showWindows = false
    @ViewState private var showShortcuts = false
    private var controller: TilingController { model.tiling }
    private var settings: TilingScreenSettings { controller.settings(for: model.targetDisplay) }
    private var display: DisplayChoice? { model.displays.first { $0.id == model.targetDisplay } }
    private var screenFrame: CGRect { display?.visibleFrame ?? CGRect(x: 0, y: 0, width: 1512, height: 982) }
    private var windows: [TiledWindowChoice] { controller.windows(for: model.targetDisplay) }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            TilingLayoutPicker(selection: screenBinding(\.layout), compact: true)
            Card {
                HStack(alignment: .center, spacing: 24) {
                    TilingPreview(settings: settings, screenFrame: screenFrame, windows: windows)
                        .frame(width: 240, height: 155)
                    VStack(alignment: .leading, spacing: 14) {
                        VStack(alignment: .leading, spacing: 7) {
                            HStack {
                                Text("Windows per screen").font(.system(size: 12, weight: .medium))
                                Spacer(minLength: 0)
                                Text(settings.layout.title).font(.system(size: 11)).foregroundStyle(.secondary)
                            }
                            TilingCapacityPicker(settings: settings, screenFrame: screenFrame, selection: screenBinding(\.capacity), compact: true)
                        }
                        VStack(alignment: .leading, spacing: 7) {
                            Text("Main window").font(.system(size: 12, weight: .medium))
                            Picker("Main window size", selection: screenBinding(\.mainShare)) {
                                Text("Half").tag(0.5)
                                Text("60%").tag(0.6)
                                Text("Two-thirds").tag(2.0 / 3.0)
                                if ![0.5, 0.6, 2.0 / 3.0].contains(where: { abs($0 - settings.mainShare) < 0.001 }) {
                                    Text("\(Int((settings.mainShare * 100).rounded()))%").tag(settings.mainShare)
                                }
                            }.pickerStyle(.segmented).labelsHidden()
                        }
                        HStack(spacing: 10) {
                            Text("Spacing").font(.system(size: 12, weight: .medium))
                            Slider(value: screenBinding(\.gap), in: 0...32, step: 1).accessibilityLabel("Space between windows")
                            Text("\(Int(settings.gap)) pt").font(.system(size: 11)).monospacedDigit().foregroundStyle(.secondary).frame(width: 35)
                        }
                    }.frame(maxWidth: .infinity)
                }.padding(17)
            }
            TilingQuickActions(controller: controller)
            Card {
                SettingRow(title: "New windows", note: controller.preferences.newWindows == .float ? "New windows keep their position until you choose Add to tiling. Windows already tiled stay managed." : "New windows join the current display’s layout automatically while tiling is on.") {
                    Picker("New windows", selection: preferenceBinding(\.newWindows)) {
                        Text("Float").tag(TilingNewWindows.float)
                        Text("Join tiling").tag(TilingNewWindows.joinTiling)
                    }.labelsHidden().frame(width: 165)
                        .help("Choose whether newly opened windows stay floating or join automatic tiling.")
                }
                Divider().padding(.horizontal, 18)
                SettingRow(title: "When the screen is full", note: controller.preferences.stackOverflow ? "Windows added to tiling stack in the tile you’re using. Cycle through them with the stack shortcuts." : "Windows added to a full layout keep their position until a tile becomes available.") {
                    Picker("When the screen is full", selection: preferenceBinding(\.stackOverflow)) {
                        Text("Stack in active tile").tag(true)
                        Text("Float").tag(false)
                    }.labelsHidden().frame(width: 165)
                }
                Divider().padding(.horizontal, 18)
                SettingRow(title: "Moving to a full display", note: "Choose what happens when a window reaches a display that has no free tile.") {
                    Picker("Moving to a full display", selection: preferenceBinding(\.crossDisplayOverflow)) {
                        ForEach(TilingCrossDisplayOverflow.allCases) { Text($0.title).tag($0) }
                    }.labelsHidden().frame(width: 165)
                }
                if let path = controller.activeAppPath {
                    Divider().padding(.horizontal, 18)
                    SettingRow(title: "Tile \(controller.activeAppName)", note: "Keep this app in the layout, or let its windows float.") {
                        Toggle("Tile \(controller.activeAppName)", isOn: Binding(get: { controller.activeAppIsTiled }, set: { _ in controller.toggleApp(path: path) }))
                            .labelsHidden().toggleStyle(.switch).controlSize(.small)
                    }
                }
            }
            DisclosureGroup("Windows & stacks", isExpanded: $showWindows) {
                VStack(alignment: .leading, spacing: 12) {
                    TilingWindowsList(controller: controller, displayID: model.targetDisplay)
                    if !controller.preferences.excludedApps.isEmpty {
                        SectionCaption(text: "Apps that stay floating")
                        Card {
                            ForEach(controller.preferences.excludedApps, id: \.self) { path in
                                HStack(spacing: 10) {
                                    Image(nsImage: NSWorkspace.shared.icon(forFile: path)).resizable().frame(width: 25, height: 25)
                                    Text(URL(fileURLWithPath: path).deletingPathExtension().lastPathComponent).font(.system(size: 12))
                                    Spacer()
                                    Button("Include in tiling") { controller.toggleApp(path: path) }.buttonStyle(QuietButtonStyle())
                                }.padding(13)
                            }
                        }
                    }
                    if !controller.learnedSizes.isEmpty {
                        HStack {
                            SectionCaption(text: "Learned minimum sizes")
                            Spacer()
                            if controller.learnedSizes.count > 1 {
                                Button("Forget all") { controller.forgetMinimums() }
                                    .buttonStyle(.plain).font(.system(size: 11)).foregroundStyle(Design.accent)
                            }
                        }
                        Card {
                            ForEach(controller.learnedSizes) { item in
                                HStack(spacing: 10) {
                                    Image(nsImage: NSWorkspace.shared.icon(forFile: item.path)).resizable().frame(width: 25, height: 25)
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(item.name).font(.system(size: 12))
                                        Text("At least \(Int(item.size.width)) × \(Int(item.size.height)) pt")
                                            .font(.system(size: 10)).foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Button("Forget") { controller.forgetMinimums(path: item.path) }.buttonStyle(QuietButtonStyle())
                                }.padding(13)
                            }
                        }
                        Text("Apps that need more room stay floating. Forget a size after an app changes, then retile when you’re ready.")
                            .font(.system(size: 10)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                }.padding(.top, 12)
            }.font(.system(size: 12, weight: .medium))
            DisclosureGroup("Appearance & mouse", isExpanded: $showAppearance) {
                appearanceSettings.padding(.top, 12)
            }.font(.system(size: 12, weight: .medium))
            DisclosureGroup("Keyboard shortcuts", isExpanded: $showShortcuts) {
                TilingShortcutGuide(controller: controller).padding(.top, 12)
            }.font(.system(size: 12, weight: .medium))
            Text("Each display remembers its own layout. Dialogs, hidden apps and full-screen windows stay out of the way. Pause stops automatic movement. Undo goes back one move.")
                .font(.system(size: 11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }

    private var appearanceSettings: some View {
        Card {
            SettingRow(title: "Window highlight", note: "Make the active window easier to find.") {
                Picker("Window highlight", selection: preferenceBinding(\.highlight)) {
                    ForEach(TilingHighlight.allCases) { Text($0.title).tag($0) }
                }.labelsHidden().frame(width: 165)
            }
            if controller.preferences.highlight != .none {
                Divider().padding(.horizontal, 18)
                SettingRow(title: "Border thickness", note: "Keep the highlight subtle or make it easier to see.") {
                    HStack(spacing: 9) {
                        Slider(value: preferenceBinding(\.borderWidth), in: 2...6, step: 1).frame(width: 110).accessibilityLabel("Border thickness")
                        Text("\(Int(controller.preferences.borderWidth)) pt").font(.system(size: 11)).monospacedDigit().frame(width: 30)
                    }
                }
            }
            Divider().padding(.horizontal, 18)
            SettingRow(title: "Highlight color", note: "A quiet accent around your windows.") {
                HStack(spacing: 8) {
                    ForEach(TilingColor.allCases) { color in
                        Button { controller.preferences.highlightColor = color } label: {
                            Circle().fill(color.color).frame(width: 18, height: 18)
                                .padding(3)
                                .overlay(Circle().strokeBorder(controller.preferences.highlightColor == color ? color.color : .clear, lineWidth: 1.5))
                        }.buttonStyle(.plain).accessibilityLabel(color.title)
                            .accessibilityAddTraits(controller.preferences.highlightColor == color ? .isSelected : [])
                    }
                }
            }
            Divider().padding(.horizontal, 18)
            SettingRow(title: "No peek dimming", note: "How much to dim the other windows when No peek is on.") {
                HStack(spacing: 9) {
                    Slider(value: preferenceBinding(\.dimAmount), in: 0.1...0.9, step: 0.05).frame(width: 110).accessibilityLabel("No peek dimming")
                    Text("\(Int((controller.preferences.dimAmount * 100).rounded()))%").font(.system(size: 11)).monospacedDigit().frame(width: 30)
                }
            }
            Divider().padding(.horizontal, 18)
            SettingRow(title: "Blur inactive windows", note: "Add a soft blur while No peek is on.") {
                Toggle("Blur inactive windows", isOn: preferenceBinding(\.blurInactive)).labelsHidden().toggleStyle(.switch).controlSize(.small)
            }
            Divider().padding(.horizontal, 18)
            SettingRow(title: "Clean Space background", note: "A calm background for one window, presentations and screen sharing.") {
                Picker("Clean Space background", selection: preferenceBinding(\.cleanSpaceColor)) {
                    ForEach(TilingCleanSpaceColor.allCases) { Text($0.title).tag($0) }
                }.labelsHidden().frame(width: 165)
            }
            Divider().padding(.horizontal, 18)
            SettingRow(title: "Quick actions above windows", note: "Hover near a tiled window’s top edge to focus, float, swap or move it.") {
                Toggle("Quick actions above windows", isOn: preferenceBinding(\.quickActions)).labelsHidden().toggleStyle(.switch).controlSize(.small)
            }
            Divider().padding(.horizontal, 18)
            SettingRow(title: "Activate windows on hover", note: "Bring a window forward when the pointer enters it.") {
                Toggle("Activate windows on hover", isOn: preferenceBinding(\.focusFollowsMouse)).labelsHidden().toggleStyle(.switch).controlSize(.small)
            }
            Divider().padding(.horizontal, 18)
            SettingRow(title: "Keep an edge clear", note: "Reserve room for another dock or desktop bar on this display.") {
                Picker("Reserved screen edge", selection: screenBinding(\.reservedEdge)) {
                    ForEach(TilingReservedEdge.allCases) { Text($0.title).tag($0) }
                }.labelsHidden().frame(width: 105)
            }
            if settings.reservedEdge != .none {
                HStack(spacing: 12) {
                    Text("Reserved space").font(.system(size: 12))
                    Slider(value: screenBinding(\.reservedSpace), in: 0...160, step: 4).accessibilityLabel("Reserved edge space")
                    Text("\(Int(settings.reservedSpace)) pt").font(.system(size: 11)).monospacedDigit().foregroundStyle(.secondary).frame(width: 45)
                }.padding(.horizontal, 18).padding(.bottom, 17)
            }
        }
    }

    private func screenBinding<Value>(_ key: WritableKeyPath<TilingScreenSettings, Value>) -> Binding<Value> {
        Binding(get: { controller.settings(for: model.targetDisplay)[keyPath: key] }, set: { value in
            var settings = controller.settings(for: model.targetDisplay)
            settings[keyPath: key] = value
            controller.updateSettings(settings, for: model.targetDisplay)
        })
    }
    private func preferenceBinding<Value>(_ key: WritableKeyPath<TilingPreferences, Value>) -> Binding<Value> {
        Binding(get: { controller.preferences[keyPath: key] }, set: { controller.preferences[keyPath: key] = $0 })
    }
}

struct TilingLayoutPicker: View {
    @Binding var selection: TilingLayout
    var compact = false
    var body: some View {
        HStack(spacing: compact ? 6 : 8) {
            ForEach(TilingLayout.allCases) { layout in
                Button { selection = layout } label: {
                    VStack(spacing: 8) {
                        TilingGlyph(layout: layout, count: layout == .grid ? 4 : 3)
                            .frame(width: compact ? 45 : 66, height: compact ? 26 : 40)
                        Text(layout.title).font(.system(size: compact ? 10 : 12, weight: selection == layout ? .semibold : .regular))
                    }.frame(maxWidth: .infinity).padding(.vertical, compact ? 9 : 13)
                        .background(selection == layout ? Design.accent.opacity(0.09) : Design.surface, in: RoundedRectangle(cornerRadius: 9))
                        .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(selection == layout ? Design.accent.opacity(0.7) : Design.line))
                }.buttonStyle(.plain).accessibilityLabel("\(layout.title) layout")
                    .accessibilityAddTraits(selection == layout ? .isSelected : [])
            }
        }
    }
}

struct TilingGlyph: View {
    var layout: TilingLayout
    var count: Int
    var share = 0.5
    var body: some View {
        GeometryReader { geometry in
            let canvas = CGRect(x: 0, y: 0, width: count > 4 ? 2560 : 1920, height: 1080)
            let settings = TilingScreenSettings(layout: layout, capacity: count, gap: 45, mainShare: share)
            let frames = TilingGeometry.frames(in: canvas, settings: settings, count: count)
            let xScale = geometry.size.width / canvas.width
            let yScale = geometry.size.height / canvas.height
            ForEach(frames.indices, id: \.self) { index in
                RoundedRectangle(cornerRadius: 2)
                    .fill(Design.accent.opacity(index == 0 ? 0.75 : 0.35))
                    .frame(width: max(1, frames[index].width * xScale), height: max(1, frames[index].height * yScale))
                    .position(x: frames[index].midX * xScale, y: geometry.size.height - frames[index].midY * yScale)
            }
        }.accessibilityHidden(true)
    }
}

struct TilingCapacityPicker: View {
    let settings: TilingScreenSettings
    let screenFrame: CGRect
    @Binding var selection: Int
    var compact = false
    private var maximum: Int { TilingGeometry.maxCapacity(in: screenFrame, layout: settings.layout) }
    var body: some View {
        HStack(spacing: 7) {
            if !compact { Text("Tiles").font(.system(size: 12)).foregroundStyle(.secondary) }
            ForEach(1...maximum, id: \.self) { count in
                Button { selection = count } label: {
                    HStack(spacing: 7) {
                        if !compact { TilingGlyph(layout: settings.layout, count: count).frame(width: 27, height: 19) }
                        Text("\(count)").font(.system(size: 12, weight: selection == count ? .semibold : .regular)).monospacedDigit()
                    }.frame(maxWidth: .infinity).padding(.vertical, 7)
                        .background(selection == count ? Design.accent.opacity(0.1) : Color.primary.opacity(0.025), in: RoundedRectangle(cornerRadius: 6))
                        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(selection == count ? Design.accent.opacity(0.65) : .clear))
                }.buttonStyle(.plain).accessibilityLabel("\(count) \(count == 1 ? "tile" : "tiles")")
                    .accessibilityAddTraits(selection == count ? .isSelected : [])
            }
        }
    }
}

struct TilingPreview: View {
    let settings: TilingScreenSettings
    let screenFrame: CGRect
    let windows: [TiledWindowChoice]
    var compact = false
    var body: some View {
        GeometryReader { geometry in
            let canvas = CGRect(origin: .zero, size: screenFrame.size)
            let scale = min(geometry.size.width / max(1, canvas.width), geometry.size.height / max(1, canvas.height))
            let size = CGSize(width: canvas.width * scale, height: canvas.height * scale)
            let frames = TilingGeometry.frames(in: canvas, settings: settings, count: settings.capacity)
            ZStack {
                RoundedRectangle(cornerRadius: 8).fill(Design.canvas)
                RoundedRectangle(cornerRadius: 8).strokeBorder(Design.line)
                ForEach(frames.indices, id: \.self) { index in
                    let members = windows.filter { $0.tile == index }
                    let front = members.first
                    let rect = frames[index]
                    RoundedRectangle(cornerRadius: compact ? 4 : 6)
                        .fill(Design.accent.opacity(index == 0 ? 0.13 : 0.055))
                        .overlay(RoundedRectangle(cornerRadius: compact ? 4 : 6).strokeBorder(Design.accent.opacity(index == 0 ? 0.6 : 0.25)))
                        .overlay {
                            VStack(spacing: compact ? 3 : 6) {
                                if let front {
                                    Image(nsImage: NSWorkspace.shared.icon(forFile: front.path)).resizable().frame(width: compact ? 22 : 30, height: compact ? 22 : 30)
                                    if !compact && rect.height * scale > 70 {
                                        Text(front.name).font(.system(size: 11, weight: .medium)).lineLimit(1)
                                    }
                                } else {
                                    Text("\(index + 1)").font(.system(size: compact ? 13 : 18, weight: .medium)).foregroundStyle(Design.accent.opacity(0.6))
                                }
                            }.padding(4)
                        }
                        .overlay(alignment: .topTrailing) {
                            if members.count > 1 {
                                Text("\(members.count)").font(.system(size: 9, weight: .semibold)).padding(.horizontal, 5).padding(.vertical, 3)
                                    .background(Design.surface, in: Capsule()).padding(5)
                            }
                        }
                        .frame(width: max(1, rect.width * scale), height: max(1, rect.height * scale))
                        .position(x: rect.midX * scale, y: size.height - rect.midY * scale)
                }
            }.frame(width: size.width, height: size.height)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }.accessibilityLabel("\(settings.layout.title) layout preview, \(settings.capacity) tiles")
    }
}

struct TilingQuickActions: View {
    @Bindable var controller: TilingController
    var compact = false
    var body: some View {
        HStack(spacing: compact ? 6 : 9) {
            action("Focus", symbol: "arrow.up.left.and.arrow.down.right", selected: controller.focusActive) { controller.toggleFocus() }
            action("No peek", symbol: "eye.slash", selected: controller.preferences.noPeek) { controller.toggleNoPeek() }
            action("Tab View", symbol: "square.stack", selected: controller.tabViewVisible) { controller.showTabView() }
            action("Clean Space", symbol: "sparkles", selected: controller.cleanSpaceActive) { controller.cleanSpace() }
        }
    }
    private func action(_ title: String, symbol: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: compact ? 5 : 7) {
                Image(systemName: symbol).font(.system(size: compact ? 14 : 17, weight: .regular))
                Text(title).font(.system(size: compact ? 9 : 11, weight: .medium)).lineLimit(1)
            }.frame(maxWidth: .infinity).padding(.vertical, compact ? 10 : 13)
                .foregroundStyle(selected ? Design.accent : .primary)
                .background(selected ? Design.accent.opacity(0.09) : Design.surface, in: RoundedRectangle(cornerRadius: 9))
                .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(selected ? Design.accent.opacity(0.65) : Design.line))
        }.buttonStyle(.plain).accessibilityLabel(title).accessibilityAddTraits(selected ? .isSelected : [])
    }
}

struct TilingWindowsList: View {
    @Bindable var controller: TilingController
    var displayID: String
    private var windows: [TiledWindowChoice] { controller.windows(for: displayID) }
    var body: some View {
        Card {
            if windows.isEmpty {
                Text("Open an app window on this display to manage it here.")
                    .font(.system(size: 12)).foregroundStyle(.secondary).padding(18)
            } else {
                ForEach(windows) { window in
                    HStack(spacing: 10) {
                        Image(nsImage: NSWorkspace.shared.icon(forFile: window.path)).resizable().frame(width: 27, height: 27)
                        Button { controller.focusWindow(reference: window.id) } label: {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(window.name).font(.system(size: 12, weight: .medium)).lineLimit(1)
                                Text(window.isFloating ? "Floating" : "Tile \((window.tile ?? 0) + 1)\(window.stackCount > 1 ? " · \(window.stackCount) windows in stack" : "")")
                                    .font(.system(size: 10)).foregroundStyle(.secondary)
                            }.frame(maxWidth: .infinity, alignment: .leading)
                        }.buttonStyle(.plain).accessibilityLabel("Activate \(window.name)")
                        if let tile = window.tile, window.stackCount > 1 {
                            Button { controller.cycleStack(tile: tile, displayID: displayID, forward: true) } label: { Image(systemName: "rectangle.on.rectangle") }
                                .help("Next window in stack").accessibilityLabel("Next window in tile \(tile + 1)")
                        }
                        Menu {
                            Button("Make main window") { controller.promote(reference: window.id) }.disabled(window.isFloating)
                            Button("Move to next display") { controller.moveToNextDisplay(reference: window.id) }
                            if window.isFloating {
                                Button("Add to tiling") { controller.addWindowToTiling(reference: window.id) }
                                    .disabled(controller.preferences.excludedApps.contains(window.path))
                                    .help(controller.preferences.excludedApps.contains(window.path) ? "Include this app in tiling before adding its window." : "Add this window to the current desktop’s tiling.")
                            } else {
                                Button("Float window") { controller.floatWindow(reference: window.id) }
                            }
                            if controller.preferences.excludedApps.contains(window.path) {
                                Button("Tile this app") { controller.toggleApp(path: window.path) }
                            }
                            Divider()
                            Button("Close window") { controller.closeWindow(reference: window.id) }
                        } label: { Image(systemName: "ellipsis") }.menuStyle(.borderlessButton).frame(width: 23).accessibilityLabel("Actions for \(window.name)")
                    }.padding(.horizontal, 16).padding(.vertical, 11)
                    if window.id != windows.last?.id { Divider().padding(.horizontal, 16) }
                }
            }
        }
    }
}

struct TilingShortcutGuide: View {
    @Bindable var controller: TilingController
    var body: some View {
        Card {
            SettingRow(title: "Keyboard shortcuts", note: "Click a shortcut, then press your keys. Escape cancels; Delete turns it off.") {
                Toggle("Layout keyboard shortcuts", isOn: Binding(get: { controller.preferences.keyboardEnabled }, set: { controller.preferences.keyboardEnabled = $0 }))
                    .labelsHidden().toggleStyle(.switch).controlSize(.small)
            }
            Divider().padding(.horizontal, 18)
            VStack(spacing: 10) {
                ForEach(controller.shortcutPreferences.bindings) { binding in
                    HStack(spacing: 15) {
                        Text(binding.command.title).font(.system(size: 11)).foregroundStyle(.secondary)
                        Spacer(minLength: 8)
                        TilingShortcutRecorder(shortcut: binding.shortcut, changed: { shortcut in
                            controller.setShortcut(shortcut, for: binding.command)
                        }, recordingChanged: { controller.setShortcutRecording($0) }).frame(width: 140, height: 25)
                            .accessibilityLabel("Shortcut for \(binding.command.title)")
                        Menu {
                            Button("Turn off") { controller.setShortcut(nil, for: binding.command) }
                            Button("Use default") {
                                let original = TilingShortcutBinding.defaults.first { $0.command == binding.command }
                                controller.setShortcut(original?.shortcut, for: binding.command)
                            }
                        } label: { Image(systemName: "ellipsis") }.menuStyle(.borderlessButton).frame(width: 18)
                            .accessibilityLabel("Options for \(binding.command.title)")
                    }
                }
            }.padding(18)
            Divider().padding(.horizontal, 18)
            Text("Shortcuts need Control, Option or Command. DeskWisp checks duplicates and reserved system keys. ⌘-drag a tiled window to swap places.")
                .font(.system(size: 10)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true).padding(18)
        }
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
        button.bezelStyle = .rounded
        button.font = .monospacedSystemFont(ofSize: 11, weight: .medium)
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

struct TilingActions: View {
    @Bindable var model: AppModel
    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 10) {
                Button(model.layoutMode == .setups ? "Tile all displays" : "Tile now") { model.tiling.tileNow(displayID: model.layoutMode == .setups ? nil : model.targetDisplay) }
                    .buttonStyle(.borderedProminent).controlSize(.large)
                Button("Undo") { model.tiling.undo() }.buttonStyle(QuietButtonStyle()).disabled(!model.tiling.canUndo)
                if model.tiling.running {
                    Button("Pause tiling") { model.tiling.pause() }.buttonStyle(QuietButtonStyle())
                }
                Spacer()
                Text(model.layoutMode == .setups ? "Every connected display" : model.targetName)
                    .font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
            }
            Text(model.tiling.status).font(.system(size: 11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }.padding(.horizontal, 32).padding(.vertical, 15).background(Design.canvas)
            .overlay(alignment: .top) { Rectangle().fill(Design.line).frame(height: 1) }
    }
}

struct TilingSetupsView: View {
    @Bindable var controller: TilingController
    var expandSavedDesktops = false
    @ViewState private var name = ""
    @ViewState private var pendingSaveName: String?
    @ViewState private var setupCountBeforeSave = 0
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Card {
                VStack(alignment: .leading, spacing: 13) {
                    Label("Capture your desktop setup", systemImage: "rectangle.3.group")
                        .font(.system(size: 14, weight: .semibold))
                    Text("Capture existing windows, layout and spacing across your displays. Visit each desktop with your usual shortcuts so DeskWisp can read its visible windows without moving them. Windows opened after you start stay out of this capture.")
                        .font(.system(size: 12)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 10) {
                        TextField("Setup name", text: $name).textFieldStyle(.roundedBorder)
                            .onSubmit(save).disabled(controller.capturingSetup)
                        Button("Capture setup", action: save).buttonStyle(QuietButtonStyle())
                            .disabled(controller.capturingSetup || name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                    if controller.capturingSetup {
                        VStack(alignment: .leading, spacing: 9) {
                            HStack(spacing: 9) {
                                ProgressView().controlSize(.small)
                                Text("Visit each desktop").font(.system(size: 12, weight: .medium))
                                Spacer(minLength: 0)
                                Button("Cancel") { controller.cancelSetupCapture() }.buttonStyle(QuietButtonStyle())
                            }
                            Text("Switch desktops on each display using your usual shortcuts. Visible desktops are captured automatically.")
                                .font(.system(size: 11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                            VStack(alignment: .leading, spacing: 5) {
                                if controller.setupCaptureProgress.isEmpty {
                                    Text(controller.status).font(.system(size: 11)).fixedSize(horizontal: false, vertical: true)
                                } else {
                                    ForEach(Array(controller.setupCaptureProgress.enumerated()), id: \.offset) { _, progress in
                                        Text(progress).font(.system(size: 11)).fixedSize(horizontal: false, vertical: true)
                                    }
                                }
                            }
                            Text("You can minimize or close this window while capture continues. The setup saves only when all desktops are captured; Cancel discards this capture and leaves saved setups unchanged.")
                                .font(.system(size: 10)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }.padding(18)
            }
            if controller.setups.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "rectangle.stack.badge.plus").font(.system(size: 27, weight: .light)).foregroundStyle(.secondary)
                    Text("A setup for each kind of day").font(.system(size: 13, weight: .medium))
                    Text("Arrange your desktops, name the setup, then visit each desktop to capture it.")
                        .font(.system(size: 12)).foregroundStyle(.secondary)
                }.frame(maxWidth: .infinity).padding(.vertical, 42)
            } else {
                SectionCaption(text: "Saved setups")
                ForEach(controller.setups) { setup in
                    TilingSetupRow(controller: controller, setup: setup, expanded: expandSavedDesktops)
                }
            }
            Text(explanation)
                .font(.system(size: 11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .onChange(of: controller.capturingSetup) { _, capturing in
            guard !capturing, let savedName = pendingSaveName else { return }
            if controller.setups.count > setupCountBeforeSave,
               controller.setups.contains(where: { $0.name == savedName }), name.trimmingCharacters(in: .whitespacesAndNewlines) == savedName {
                name = ""
            }
            pendingSaveName = nil
        }
    }
    private var explanation: String {
        let legacy = controller.setups.contains { $0.displays.contains { $0.desktops == nil } }
        return "Open setup opens the saved apps and restores windows on the desktops currently visible on your displays. To restore another desktop, switch to it and open the setup again. All-desktop setups leave other apps as they are. " +
            (legacy ? "Legacy visible-desktop setups can hide other apps without quitting them; Undo brings them back. " : "") +
            "Setups stay on this Mac and never save documents, window contents, titles or screenshots."
    }
    private func save() {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !controller.capturingSetup, !trimmed.isEmpty else { return }
        pendingSaveName = trimmed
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
        Card {
            VStack(alignment: .leading, spacing: 13) {
                HStack(spacing: 14) {
                    Image(systemName: "rectangle.3.group").font(.system(size: 22, weight: .light)).foregroundStyle(Design.accent).frame(width: 33)
                    VStack(alignment: .leading, spacing: 5) {
                        if renaming {
                            TextField("Setup name", text: $newName).textFieldStyle(.roundedBorder).onSubmit {
                                rename()
                            }.disabled(controller.capturingSetup)
                        } else {
                            Text(setup.name).font(.system(size: 13, weight: .medium))
                        }
                        Text(summary).font(.system(size: 11)).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 6)
                    if renaming {
                        Button("Save", action: rename).buttonStyle(QuietButtonStyle()).disabled(controller.capturingSetup)
                    } else {
                        Button("Open setup") { controller.activateSetup(id: setup.id) }.buttonStyle(QuietButtonStyle())
                            .disabled(controller.capturingSetup)
                        Menu {
                            Button("Capture all desktops") { controller.updateSetup(id: setup.id) }
                            Button("Rename…") { newName = setup.name; renaming = true }
                            Divider()
                            Button("Delete setup", role: .destructive) { controller.deleteSetup(id: setup.id) }
                        } label: { Image(systemName: "ellipsis") }.menuStyle(.borderlessButton).frame(width: 22)
                            .accessibilityLabel("Actions for \(setup.name)").disabled(controller.capturingSetup)
                    }
                }
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(Array(controller.setupCoverage(for: setup).enumerated()), id: \.offset) { _, coverage in
                        Text(coverage).font(.system(size: 11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                }
                DisclosureGroup("Saved desktops", isExpanded: $showDesktops) {
                    savedDesktops.padding(.top, 9)
                }.font(.system(size: 11, weight: .medium))
            }.padding(18)
        }
    }
    private var summary: String {
        let apps = "\(setup.appCount) \(setup.appCount == 1 ? "app" : "apps")"
        if setup.displays.allSatisfy({ $0.desktops == nil }) { return "\(apps) · Visible desktops only (legacy)" }
        guard setup.verifiedDesktopCount > 0 else { return "Needs verification · Capture all desktops" }
        return "\(apps) · \(setup.verifiedDesktopCount) verified \(setup.verifiedDesktopCount == 1 ? "desktop" : "desktops") · \(setup.windowCount) \(setup.windowCount == 1 ? "window" : "windows")" +
            (setup.needsDesktopVerification ? " · Needs verification" : "")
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
                                    Text("Desktop \(desktop.ordinal)").font(.system(size: 11, weight: .medium))
                                    Spacer(minLength: 8)
                                    if desktop.verifiedVisibleCapture {
                                        let appCount = Set(desktop.tiles.flatMap { $0 }).count
                                        Text("\(appCount) \(appCount == 1 ? "app" : "apps") · \(desktop.windowCount) \(desktop.windowCount == 1 ? "window" : "windows")")
                                            .font(.system(size: 10)).foregroundStyle(.secondary)
                                    } else {
                                        Text("Needs verification").font(.system(size: 10, weight: .medium)).foregroundStyle(.secondary)
                                    }
                                }
                                Text(desktop.verifiedVisibleCapture ? appsDescription(desktop.tiles) : "Visit this desktop during capture to verify its windows.")
                                    .font(.system(size: 11)).foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }.padding(.leading, 12).padding(.vertical, 3)
                        }
                    } else {
                        Text("Visible desktop only (legacy)").font(.system(size: 11)).foregroundStyle(.secondary)
                        Text(appsDescription(display.tiles)).font(.system(size: 11)).foregroundStyle(.secondary)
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
    private var settings: TilingScreenSettings { controller.settings(for: model.targetDisplay) }
    private var frame: CGRect { model.displays.first(where: { $0.id == model.targetDisplay })?.visibleFrame ?? CGRect(x: 0, y: 0, width: 1512, height: 982) }
    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            HStack(spacing: 9) {
                Image(systemName: "wind").font(.system(size: 20)).foregroundStyle(Design.accent)
                VStack(alignment: .leading, spacing: 3) {
                    Text("DeskWisp").font(.system(size: 14, weight: .semibold))
                    Text(controller.running ? "Tiling \(controller.windows(for: model.targetDisplay).filter { !$0.isFloating }.count) windows" : "Tiling paused")
                        .font(.system(size: 10)).foregroundStyle(.secondary)
                }
                Spacer()
                Toggle("Automatic tiling", isOn: Binding(get: { controller.preferences.enabled }, set: { controller.setEnabled($0) }))
                    .labelsHidden().toggleStyle(.switch).controlSize(.small)
            }
            if model.displays.count > 1 {
                Picker("Display", selection: $model.targetDisplay) {
                    ForEach(model.displays) { display in Text("\(display.number) · \(display.name)").tag(display.id) }
                }.labelsHidden().controlSize(.small)
            }
            TilingPreview(settings: settings, screenFrame: frame, windows: controller.windows(for: model.targetDisplay), compact: true).frame(height: 143)
            TilingLayoutPicker(selection: binding(\.layout), compact: true)
            TilingCapacityPicker(settings: settings, screenFrame: frame, selection: binding(\.capacity), compact: true)
            HStack(spacing: 8) {
                Button { controller.tileNow(displayID: model.targetDisplay) } label: { Label("Retile", systemImage: "arrow.clockwise").frame(maxWidth: .infinity) }
                Button { controller.preferences.highlight = controller.preferences.highlight == .none ? .active : .none } label: { Label("Borders", systemImage: "rectangle.dashed").frame(maxWidth: .infinity) }
                Button { controller.preferences.focusFollowsMouse.toggle() } label: { Label("Hover", systemImage: "cursorarrow").frame(maxWidth: .infinity) }
            }.font(.system(size: 11)).lineLimit(1).minimumScaleFactor(0.85).buttonStyle(QuietButtonStyle())
            TilingQuickActions(controller: controller, compact: true)
            if let path = controller.activeAppPath {
                HStack(spacing: 8) {
                    Image(nsImage: NSWorkspace.shared.icon(forFile: path)).resizable().frame(width: 23, height: 23)
                    Text("Tile \(controller.activeAppName)").font(.system(size: 11)).lineLimit(1)
                    Spacer()
                    Toggle("Tile \(controller.activeAppName)", isOn: Binding(get: { controller.activeAppIsTiled }, set: { _ in controller.toggleApp(path: path) }))
                        .labelsHidden().toggleStyle(.switch).controlSize(.mini)
                }
            }
            if !controller.setups.isEmpty {
                Menu {
                    ForEach(controller.setups) { setup in
                        Button(setup.name) { controller.activateSetup(id: setup.id) }
                    }
                } label: { Label("Open setup", systemImage: "rectangle.3.group").frame(maxWidth: .infinity, alignment: .leading) }
                    .font(.system(size: 11)).disabled(controller.capturingSetup)
            }
            Divider()
            HStack {
                Button("Settings…", action: onOpen).buttonStyle(.plain)
                Spacer()
                Button(model.active ? "Pause tools" : "Start tools") { model.toggleActive() }.buttonStyle(.plain)
            }.font(.system(size: 11)).foregroundStyle(.secondary)
        }.padding(17).frame(maxWidth: width).background(.regularMaterial).tint(Design.accent)
    }
    private func binding<Value>(_ key: WritableKeyPath<TilingScreenSettings, Value>) -> Binding<Value> {
        Binding(get: { controller.settings(for: model.targetDisplay)[keyPath: key] }, set: {
            var value = controller.settings(for: model.targetDisplay)
            value[keyPath: key] = $0
            controller.updateSettings(value, for: model.targetDisplay)
        })
    }
}

extension TilingColor {
    var color: Color {
        switch self {
        case .teal: Design.accent
        case .purple: Color.purple
        case .pink: Color.pink
        case .orange: Color.orange
        case .green: Color.green
        case .graphite: Color.gray
        }
    }
}
