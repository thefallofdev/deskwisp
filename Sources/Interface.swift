import SwiftUI
import AppKit

// Use the property-wrapper form. The macOS 27 Command Line Tools SDK also exports
// a same-named State macro, but does not ship its SwiftUIMacros compiler plugin.
typealias ViewState<Value> = SwiftUI.State<Value>

enum LayoutPageMode: String, CaseIterable {
    case tiling = "Tiling", setups = "Setups", saved = "Saved layouts", singleWindow = "One window"
}

enum ToolPage: String, CaseIterable, Identifiable {
    case mouse = "Mouse buttons", scrolling = "Scrolling", spaces = "Spaces", layouts = "Window layouts", screenshots = "Screenshots", general = "General"
    var id: String { rawValue }
    var icon: String { switch self { case .mouse: "computermouse"; case .scrolling: "arrow.up.and.down"; case .spaces: "rectangle.2.swap"; case .layouts: "rectangle.split.3x1"; case .screenshots: "viewfinder"; case .general: "slider.horizontal.3" } }
    var caption: String {
        switch self {
        case .mouse: "Your mouse. Your shortcuts."
        case .scrolling: "Find the feel that keeps you in flow."
        case .spaces: "Another Space. No waiting around."
        case .layouts: "A place for everything you’re working on."
        case .screenshots: "Capture it. Put it where you need it."
        case .general: "A quiet companion for your Mac."
        }
    }
}

enum Design {
    static let accent = Color(red: 0.18, green: 0.53, blue: 0.51)
    static let canvas = Color(nsColor: .windowBackgroundColor)
    static let surface = Color(nsColor: .controlBackgroundColor)
    static let line = Color.primary.opacity(0.09)
    static let radius: CGFloat = 13
}

struct QuietButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(.horizontal, 13).padding(.vertical, 8)
            .background(Design.surface.opacity(configuration.isPressed ? 0.65 : 1), in: RoundedRectangle(cornerRadius: 7))
            .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(Design.line))
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.98 : 1)
    }
}

struct Card<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 0) { content }
            .background(Design.surface, in: RoundedRectangle(cornerRadius: Design.radius))
            .overlay(RoundedRectangle(cornerRadius: Design.radius).strokeBorder(Design.line))
    }
}

struct SettingRow<Trailing: View>: View {
    var title: String
    var note: String
    @ViewBuilder var trailing: Trailing
    var body: some View {
        HStack(spacing: 20) {
            VStack(alignment: .leading, spacing: 5) {
                Text(title).font(.system(size: 13, weight: .medium))
                if !note.isEmpty { Text(note).font(.system(size: 12)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
            }
            Spacer(minLength: 12)
            trailing
        }.padding(18)
    }
}

struct SectionCaption: View {
    let text: String
    var body: some View { Text(text.uppercased()).font(.system(size: 10, weight: .semibold)).tracking(1.1).foregroundStyle(.secondary).padding(.top, 7) }
}

struct RootView: View {
    @Bindable var model: AppModel
    @ViewState private var page: ToolPage = .mouse
    init(model: AppModel, initialPage: ToolPage = .mouse) {
        self.model = model
        _page = ViewState(wrappedValue: initialPage)
    }

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            Rectangle().fill(Design.line).frame(width: 1)
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text("YOUR EVERYDAY TOOLKIT").font(.system(size: 10, weight: .semibold)).tracking(1.4).foregroundStyle(.secondary)
                    Spacer()
                    HStack(spacing: 6) {
                        Circle().fill(model.active ? Color.green : Color.secondary).frame(width: 6, height: 6)
                        Text(model.active ? "Active" : "Paused").font(.system(size: 11, weight: .medium))
                    }
                }.padding(.horizontal, 32).padding(.top, 22).padding(.bottom, 23)
                ScrollView {
                    VStack(alignment: .leading, spacing: 22) {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(page.rawValue).font(.system(size: 29, weight: .semibold)).tracking(-0.7)
                            Text(page.caption).font(.system(size: 13)).foregroundStyle(.secondary)
                        }.padding(.bottom, 3)
                        switch page {
                        case .mouse: mousePage
                        case .scrolling: scrollingPage
                        case .spaces: spacesPage
                        case .layouts: LayoutEditor(model: model)
                        case .screenshots: ScreenshotSettings(model: model)
                        case .general: generalPage
                        }
                    }.frame(maxWidth: 780, alignment: .leading).padding(.horizontal, 32).padding(.bottom, 32)
                    .frame(maxWidth: .infinity)
                }
                if page == .layouts { LayoutActions(model: model) }
                Rectangle().fill(Design.line).frame(height: 1)
                HStack(spacing: 7) {
                    Image(systemName: model.active ? "checkmark.circle" : "pause.circle").foregroundStyle(.secondary)
                    Text(model.message).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(2)
                    Spacer(minLength: 0)
                }.padding(.horizontal, 32).padding(.vertical, 13)
            }
        }.background(Design.canvas).tint(Design.accent).frame(minWidth: 930, minHeight: 720)
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Image(nsImage: NSImage(named: NSImage.applicationIconName) ?? NSImage()).resizable().frame(width: 31, height: 31).clipShape(RoundedRectangle(cornerRadius: 7))
                VStack(alignment: .leading, spacing: 3) {
                    Text("DeskWisp").font(.system(size: 16, weight: .semibold)).tracking(-0.3)
                    Text("A little more capable.").font(.system(size: 10)).foregroundStyle(.secondary)
                }
            }.padding(.horizontal, 22).padding(.top, 28).padding(.bottom, 33)
            Text("TOOLS").font(.system(size: 10, weight: .semibold)).tracking(1).foregroundStyle(.secondary).padding(.horizontal, 23).padding(.bottom, 10)
            ForEach(ToolPage.allCases.filter { $0 != .general }) { item in
                navigation(item)
            }
            Spacer()
            navigation(.general)
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 7) {
                    Image(systemName: "leaf").font(.system(size: 11))
                    Text("Local. Lightweight. Yours.").font(.system(size: 10))
                }.foregroundStyle(.secondary)
                Button { model.toggleActive() } label: {
                    HStack { Image(systemName: model.active ? "pause.fill" : "play.fill"); Text(model.active ? "Pause tools" : "Start tools"); Spacer() }
                        .font(.system(size: 12, weight: .medium))
                }.buttonStyle(QuietButtonStyle())
            }.padding(18).padding(.top, 9)
        }.frame(width: 208).background(.primary.opacity(0.022))
    }
    private func navigation(_ item: ToolPage) -> some View {
        Button { page = item } label: {
            HStack(spacing: 11) {
                Image(systemName: item.icon).font(.system(size: 14)).frame(width: 20)
                Text(item.rawValue).font(.system(size: 12, weight: page == item ? .medium : .regular))
                Spacer()
            }.foregroundStyle(page == item ? Color.primary : Color.secondary)
                .padding(.horizontal, 12).padding(.vertical, 11)
                .background(page == item ? Design.surface : .clear, in: RoundedRectangle(cornerRadius: 7))
                .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(page == item ? Design.line : .clear))
                .contentShape(Rectangle())
        }.buttonStyle(.plain).padding(.horizontal, 10).padding(.bottom, 3)
        .accessibilityAddTraits(page == item ? .isSelected : [])
    }

    private var setupNote: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "info.circle").foregroundStyle(Design.accent).padding(.top, 2)
            VStack(alignment: .leading, spacing: 5) {
                Text("One mouse, one controller").font(.system(size: 12, weight: .semibold))
                Text("Turn off Mac Mouse Fix and quit SpaceSnap Next and the original SpaceSnap before starting these tools. Your existing settings stay saved.")
                    .font(.system(size: 12)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }.padding(16).background(Design.accent.opacity(0.055), in: RoundedRectangle(cornerRadius: 10))
    }

    private var mousePage: some View {
        VStack(alignment: .leading, spacing: 19) {
            Card {
                SettingRow(title: "Mouse controls", note: "Make the buttons you already use do more.") {
                    Toggle("Mouse controls", isOn: $model.preferences.mouseEnabled).labelsHidden().toggleStyle(.switch).controlSize(.small)
                }
            }
            HStack { SectionCaption(text: "Your shortcuts"); Spacer(); Button("Restore defaults") { model.preferences.bindings = MouseBinding.defaults }.buttonStyle(.plain).font(.system(size: 11)).foregroundStyle(.secondary) }
            Card {
                ForEach(Array(model.preferences.bindings.enumerated()), id: \.element.id) { index, binding in
                    HStack(spacing: 14) {
                        Image(systemName: binding.button == 3 ? "computermouse" : "computermouse.fill").foregroundStyle(.secondary).frame(width: 24)
                        Text(binding.label).font(.system(size: 12, weight: .medium)).frame(width: 154, alignment: .leading)
                        Image(systemName: "arrow.right").font(.system(size: 10)).foregroundStyle(.tertiary)
                        Spacer(minLength: 8)
                        Picker(binding.label, selection: $model.preferences.bindings[index].action) {
                            ForEach(MouseAction.allCases) { action in Label(action.title, systemImage: action.symbol).tag(action) }
                        }.labelsHidden().frame(width: 194)
                    }.padding(.horizontal, 18).padding(.vertical, 15)
                    if index != model.preferences.bindings.count - 1 { Divider().padding(.leading, 56) }
                }
            }.disabled(!model.preferences.mouseEnabled)
            Text("Actions happen on press. Unassigned buttons keep their usual behaviour.").font(.system(size: 11)).foregroundStyle(.secondary)
            if !model.conflicts.isEmpty { setupNote }
            if !model.trusted { accessCard }
        }
    }

    private var scrollingPage: some View {
        VStack(alignment: .leading, spacing: 19) {
            Card {
                SettingRow(title: "Mouse scrolling", note: "Tune the scroll wheel independently of your trackpad.") {
                    Toggle("Mouse scrolling", isOn: $model.preferences.scrollEnabled).labelsHidden().toggleStyle(.switch).controlSize(.small)
                }
                Divider().padding(.horizontal, 18)
                SettingRow(title: "Smooth scrolling", note: "A quick response with a soft finish.") {
                    Toggle("Smooth scrolling", isOn: $model.preferences.smoothScroll).labelsHidden().toggleStyle(.switch).controlSize(.small)
                }
            }
            HStack {
                SectionCaption(text: "Feel")
                Spacer()
                Button("Reset to recommended") { model.preferences.useScrollPreset(.smooth) }.buttonStyle(.plain).font(.system(size: 11)).foregroundStyle(Design.accent)
            }
            HStack(spacing: 10) {
                ForEach(ScrollFeel.allCases) { feel in
                    Button { model.preferences.useScrollPreset(feel) } label: {
                        VStack(alignment: .leading, spacing: 5) {
                            Text(feel.rawValue).font(.system(size: 12, weight: .semibold))
                            Text(feel == .smooth ? "Recommended" : (feel == .precise ? "Smaller movements" : "Cover more ground")).font(.system(size: 10)).foregroundStyle(.secondary)
                        }.frame(maxWidth: .infinity, alignment: .leading).padding(13)
                            .background(Design.surface, in: RoundedRectangle(cornerRadius: 9))
                            .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(model.preferences.scrollSpeed == feel.speed && model.preferences.smoothness == feel.response ? Design.accent : Design.line))
                    }.buttonStyle(.plain)
                }
            }
            Card {
                sliderRow("Scroll speed", value: $model.preferences.scrollSpeed, range: 0.25...3, trailing: String(format: "%.2g×", model.preferences.scrollSpeed), low: "Slower", high: "Faster")
                Divider().padding(.horizontal, 18)
                sliderRow("Glide", value: $model.preferences.smoothness, range: 0.025...0.12, trailing: model.preferences.smoothness < 0.05 ? "Short" : "Flowing", low: "Short", high: "Long").disabled(!model.preferences.smoothScroll)
            }.disabled(!model.preferences.scrollEnabled)
            SectionCaption(text: "Direction")
            Card {
                SettingRow(title: "Reverse vertical", note: "Flip the wheel’s up and down direction.") { Toggle("Reverse vertical", isOn: $model.preferences.reverseVertical).labelsHidden().toggleStyle(.switch).controlSize(.small) }
                Divider().padding(.horizontal, 18)
                SettingRow(title: "Reverse horizontal", note: "Flip left and right scrolling.") { Toggle("Reverse horizontal", isOn: $model.preferences.reverseHorizontal).labelsHidden().toggleStyle(.switch).controlSize(.small) }
            }.disabled(!model.preferences.scrollEnabled)
            Text("Tuned for notched mouse wheels. Slow turns stay precise; faster turns travel farther. Click or type to stop the glide. Trackpads keep native scrolling.")
                .font(.system(size: 11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }
    private func sliderRow(_ title: String, value: Binding<Double>, range: ClosedRange<Double>, trailing: String, low: String, high: String) -> some View {
        VStack(spacing: 12) {
            HStack { Text(title).font(.system(size: 13, weight: .medium)); Spacer(); Text(trailing).font(.system(size: 12, weight: .medium)).monospacedDigit().foregroundStyle(.secondary) }
            Slider(value: value, in: range).accessibilityLabel(title)
            HStack { Text(low); Spacer(); Text(high) }.font(.system(size: 10)).foregroundStyle(.secondary)
        }.padding(18)
    }

    private var spacesPage: some View {
        VStack(alignment: .leading, spacing: 20) {
            Label("Switches the display under your pointer", systemImage: "display")
                .font(.system(size: 13, weight: .medium)).foregroundStyle(.secondary)
            Card {
                SettingRow(title: "Instant Spaces", note: "Switch quickly, then click and type right away.") { Toggle("Instant Spaces", isOn: $model.preferences.spacesEnabled).labelsHidden().toggleStyle(.switch).controlSize(.small) }
                Divider().padding(.horizontal, 18)
                SettingRow(title: "Include keyboard shortcuts", note: "Use the same fast switch for your macOS Space shortcuts.") { Toggle("Include keyboard shortcuts", isOn: $model.preferences.keyboardSpaces).labelsHidden().toggleStyle(.switch).controlSize(.small) }
            }
            HStack {
                Button { _ = model.input.perform(.previousSpace) } label: { Label("Previous Space", systemImage: "arrow.left") }
                Button { _ = model.input.perform(.nextSpace) } label: { Label("Next Space", systemImage: "arrow.right") }
            }.buttonStyle(QuietButtonStyle()).disabled(!model.active)
            Text(model.lastAction).font(.system(size: 11)).foregroundStyle(.secondary)
            Text("Targets the display under your pointer. Built for macOS 27; system updates may require a compatibility update.").font(.system(size: 11)).foregroundStyle(.secondary)
        }
    }
    private var accessCard: some View {
        Card {
            SettingRow(title: "Allow control of your Mac", note: "Open Device Control and Data Access, then use Add to choose DeskWisp.app.") {
                Button("Open Device Control") { model.openPrivacy() }.buttonStyle(QuietButtonStyle())
            }
        }
    }
    private var generalPage: some View {
        VStack(alignment: .leading, spacing: 20) {
            Card {
                SettingRow(title: "Device Control access", note: model.trusted ? "Ready for mouse controls and window layouts." : "Use Add in System Settings to choose DeskWisp.app.") { Button("Open Device Control") { model.openPrivacy() }.buttonStyle(QuietButtonStyle()) }
                Divider().padding(.horizontal, 18)
                SettingRow(title: "Input controller", note: model.conflicts.isEmpty ? "No competing controller detected." : "Running: " + model.conflicts.joined(separator: ", ")) { Image(systemName: model.conflicts.isEmpty ? "checkmark.circle" : "pause.circle").foregroundStyle(.secondary) }
            }
            setupNote
            SectionCaption(text: "Made to stay out of your way")
            Text("Settings live on this Mac. No account, analytics, or cloud service. Close this window and your tools remain in the menu bar.").font(.system(size: 13)).foregroundStyle(.secondary).lineSpacing(4)
            Text("DeskWisp · Development preview 0.6").font(.system(size: 11)).foregroundStyle(.secondary).lineSpacing(4)
        }
    }
}

struct ScreenshotSettings: View {
    @Bindable var model: AppModel
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Card {
                SettingRow(title: "Manage screenshot shortcuts", note: "Separate destinations for each capture. Works while tools are active.") {
                    Toggle("Manage screenshot shortcuts", isOn: Binding(get: { model.screenshotPreferences.enabled }, set: { model.setScreenshotControls($0) }))
                        .labelsHidden().toggleStyle(.switch).controlSize(.small)
                }
            }
            ForEach(model.screenshotPreferences.bindings) { binding in
                Card {
                    SettingRow(title: binding.kind.title, note: binding.output == .clipboard ? "Ready to paste. No file or floating thumbnail." : "Click the thumbnail to edit, or let it save to your screenshot folder.") {
                        Picker("\(binding.kind.title) destination", selection: Binding(get: { binding.output }, set: {
                            var updated = binding; updated.output = $0; model.editScreenshotBinding(updated)
                        })) {
                            ForEach(ScreenshotOutput.allCases) { Text($0.title).tag($0) }
                        }.labelsHidden().frame(width: 172)
                    }
                    Divider().padding(.horizontal, 18)
                    HStack(spacing: 8) {
                        Text("Shortcut").font(.system(size: 12)).foregroundStyle(.secondary)
                        Spacer()
                        Picker("\(binding.kind.title) modifiers", selection: Binding(get: { binding.shortcut.modifiers }, set: {
                            var updated = binding; updated.shortcut.modifiers = $0; model.editScreenshotBinding(updated)
                        })) {
                            ForEach(ScreenshotModifiers.allCases) { Text($0.title).tag($0) }
                        }.labelsHidden().frame(width: 105)
                        Picker("\(binding.kind.title) key", selection: Binding(get: { binding.shortcut.digit }, set: {
                            var updated = binding; updated.shortcut.digit = $0; model.editScreenshotBinding(updated)
                        })) {
                            ForEach(0...9, id: \.self) { Text(String($0)).tag($0) }
                        }.labelsHidden().frame(width: 60)
                    }.padding(.horizontal, 18).padding(.vertical, 12)
                }
            }
            Label("To capture a window, use the region shortcut, then press Space. Escape cancels.", systemImage: "macwindow")
                .font(.system(size: 12)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            if model.screenshotPreferences.enabled && !model.screenshotFilePreviewsReady {
                Card {
                    SettingRow(title: "macOS screenshot settings changed", note: "File captures need files and thumbnails enabled. Clipboard captures still go straight to paste.") {
                        Button("Repair file previews") { model.setScreenshotControls(true) }.buttonStyle(QuietButtonStyle())
                    }
                }
            }
            HStack {
                Button("Use recommended setup") { model.recommendedScreenshots() }
                Button("Use macOS defaults") { model.useMacScreenshotDefaults() }
            }.buttonStyle(QuietButtonStyle())
            Text(model.screenshotMessage).font(.system(size: 12)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                .accessibilityLabel("Screenshot status: \(model.screenshotMessage)")
            Divider()
            Text("Enabling sets macOS to file captures with thumbnails; DeskWisp sends your clipboard shortcuts directly to paste. Your save folder stays unchanged. Pause or Quit uses the macOS behavior. ⌘⇧5 remains available.")
                .font(.system(size: 11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Button("Restore settings from before DeskWisp") { model.restoreScreenshotSettings() }
                .buttonStyle(.plain).foregroundStyle(Design.accent).font(.system(size: 12))
                .disabled(!model.canRestoreScreenshotSettings)
            if !model.active { Text("Start tools to use these screenshot shortcuts.").font(.system(size: 12, weight: .medium)) }
        }
    }
}

struct LayoutEditor: View {
    @Bindable var model: AppModel
    @ViewState private var search = ""
    @ViewState private var showAppLibrary = false
    @ViewState private var showAutomaticRestore = false
    private var index: Int { model.selectedLayout }
    private var layout: LayoutPreset { model.layouts[index] }
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Picker("Layout task", selection: $model.layoutMode) {
                ForEach(LayoutPageMode.allCases, id: \.self) { choice in Text(choice.rawValue).tag(choice) }
            }.pickerStyle(.segmented).labelsHidden().frame(maxWidth: 520)
            if model.layoutMode == .tiling {
                TilingDisplaySelector(model: model)
            } else if model.layoutMode != .setups {
            Card {
                HStack(spacing: 20) {
                    VStack(alignment: .leading, spacing: 9) {
                        SectionCaption(text: "Display")
                        Picker("Target display", selection: $model.targetDisplay) {
                            if !model.displays.contains(where: { $0.id == model.targetDisplay }) { Text("Display disconnected").tag(model.targetDisplay) }
                            ForEach(model.displays) { display in Text(display.label).tag(display.id) }
                        }.labelsHidden().frame(maxWidth: 380)
                        Button("Identify displays") { model.identifyDisplays() }.buttonStyle(.plain).font(.system(size: 11)).foregroundStyle(Design.accent)
                    }
                    Spacer(minLength: 0)
                    DisplayMap(displays: model.displays, selected: $model.targetDisplay).frame(width: 165, height: 76)
                }.padding(17)
            }
            }
            switch model.layoutMode {
            case .tiling: TilingSettingsView(model: model)
            case .setups: TilingSetupsView(controller: model.tiling)
            case .singleWindow: singleWindowEditor
            case .saved: savedLayoutEditor
            }
        }
        .onAppear { if model.layoutMode == .singleWindow { model.refreshSingleWindows() } }
        .onChange(of: model.targetDisplay) { _, _ in if model.layoutMode == .singleWindow { model.refreshSingleWindows() } }
        .onChange(of: model.layoutMode) { _, newMode in
            if newMode == .singleWindow { model.refreshSingleWindows() } else if newMode == .saved { model.selectLayout() }
        }
    }
    private var singleWindowEditor: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Give one window room to breathe on this desktop. The gap follows the usable screen area, below the menu bar and above the Dock.")
                .font(.system(size: 12)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Card {
                VStack(alignment: .leading, spacing: 16) {
                    HStack {
                        SectionCaption(text: "Window")
                        Spacer()
                        Button("Refresh windows") { model.refreshSingleWindows() }.buttonStyle(QuietButtonStyle())
                    }
                    Picker("Choose window", selection: $model.selectedWindow) {
                        Text(model.singleWindowChoices.isEmpty ? "No adjustable windows found" : "Choose a window").tag(Optional<WindowReference>.none)
                        ForEach(model.singleWindowChoices) { choice in Text(choice.name).tag(Optional(choice.id)) }
                    }.frame(maxWidth: 400)
                    HStack(spacing: 12) {
                        Text("Edge gap").font(.system(size: 12))
                        Slider(value: $model.singleWindowGap, in: 8...48, step: 2).frame(maxWidth: 240).accessibilityLabel("Edge gap")
                        Text("\(Int(model.singleWindowGap)) pt").font(.system(size: 11)).monospacedDigit().foregroundStyle(.secondary).frame(width: 40, alignment: .leading)
                    }
                    SingleWindowPreview(gap: model.singleWindowGap).frame(height: 180)
                }.padding(18)
            }
            Text("Only the chosen window moves. Full-screen, minimized and hidden windows are excluded. Use Undo to restore its previous size and position.")
                .font(.system(size: 11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }
    private var savedLayoutEditor: some View {
        VStack(alignment: .leading, spacing: 18) {
            Card {
                SettingRow(title: "Start with current windows", note: "Detect this display’s windows and their arrangement.") {
                    Button("Use current windows") { model.detectLayout() }.buttonStyle(QuietButtonStyle())
                }
            }
            HStack(spacing: 12) {
                Picker("Saved layout", selection: $model.selectedLayout) {
                    ForEach(Array(model.layouts.enumerated()), id: \.element.id) { i, preset in Text(preset.name).tag(i) }
                }.labelsHidden().frame(width: 175)
                TextField("Layout name", text: $model.layouts[index].name).textFieldStyle(.plain).font(.system(size: 13, weight: .medium))
                Spacer()
                Button { model.newLayout() } label: { Label("New", systemImage: "plus") }.buttonStyle(QuietButtonStyle())
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 7), count: 7), spacing: 7) {
                ForEach(LayoutStyle.allCases) { style in
                    Button { model.layouts[index].style = style } label: {
                        VStack(spacing: 7) {
                            LayoutGlyph(style: style).frame(height: 28)
                            Text(style.title).font(.system(size: 9, weight: .medium)).lineLimit(1).minimumScaleFactor(0.8)
                        }.padding(.vertical, 10).padding(.horizontal, 8).frame(maxWidth: .infinity)
                            .background(layout.style == style ? Design.accent.opacity(0.1) : Design.surface, in: RoundedRectangle(cornerRadius: 8))
                            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(layout.style == style ? Design.accent.opacity(0.7) : Design.line))
                    }.buttonStyle(.plain).accessibilityLabel(style.title).accessibilityAddTraits(layout.style == style ? .isSelected : [])
                }
            }
            Card {
                HStack {
                    Text("PREVIEW").font(.system(size: 9, weight: .semibold)).tracking(1).foregroundStyle(.secondary)
                    Spacer()
                    Stepper("\(layout.apps.count) windows", value: Binding(get: { layout.apps.count }, set: { model.resizeSlots($0) }), in: 2...6).font(.system(size: 11)).frame(width: 120)
                }.padding(.horizontal, 17).padding(.top, 14)
                GeometryReader { geo in
                    let frames = layout.style.frames(in: CGRect(origin: .zero, size: geo.size), count: layout.apps.count, gap: layout.gap * 0.5, split: layout.split)
                    ForEach(layout.apps.indices, id: \.self) { slot in
                        AppSlot(path: layout.apps[slot], number: slot + 1, compact: frames[slot].height < 105, choose: { model.chooseApp(slot: slot) }, clear: { model.clearSlot(slot) })
                            .frame(width: frames[slot].width, height: frames[slot].height)
                            .position(x: frames[slot].midX, y: geo.size.height - frames[slot].midY)
                            .dropDestination(for: URL.self) { urls, _ in
                                guard let url = urls.first else { return false }
                                model.assign(url: url, slot: slot); return url.pathExtension == "app"
                            }
                    }
                }.frame(height: 185).padding(10)
                Divider()
                HStack(spacing: 12) {
                    Text("Gap").font(.system(size: 12))
                    Slider(value: $model.layouts[index].gap, in: 0...32, step: 2).frame(maxWidth: 130).accessibilityLabel("Window spacing")
                    Text("\(Int(layout.gap)) pt").font(.system(size: 11)).monospacedDigit().foregroundStyle(.secondary).frame(width: 37, alignment: .leading)
                    Spacer()
                    if layout.style.usesSplit {
                        Text("Focus size").font(.system(size: 12))
                        Slider(value: Binding(get: { layout.split }, set: { model.layouts[index].focusShare = $0 }), in: 0.3...0.7, step: 0.025).frame(maxWidth: 130).accessibilityLabel("Focus size")
                        Text("\(Int((layout.split * 100).rounded()))%").font(.system(size: 11)).monospacedDigit().foregroundStyle(.secondary).frame(width: 32)
                    }
                }.padding(15)
            }
            DisclosureGroup("Assign apps yourself", isExpanded: $showAppLibrary) {
                VStack(spacing: 12) {
                    HStack {
                        Text("Drag an app into a slot, or click a slot to choose.").font(.system(size: 11)).foregroundStyle(.secondary)
                        Spacer()
                        TextField("Find an app", text: $search).textFieldStyle(.roundedBorder).frame(width: 160)
                    }
                    ScrollView {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 155), alignment: .leading)], alignment: .leading, spacing: 9) {
                            ForEach(model.applications.filter { search.isEmpty || $0.name.localizedCaseInsensitiveContains(search) }) { app in
                                HStack(spacing: 8) {
                                    Image(nsImage: app.icon).resizable().frame(width: 24, height: 24)
                                    Text(app.name).font(.system(size: 11)).lineLimit(1)
                                    Spacer(minLength: 0)
                                }.padding(8).background(Design.surface, in: RoundedRectangle(cornerRadius: 8)).draggable(app.url)
                                    .accessibilityLabel("Drag \(app.name) to a layout slot")
                            }
                        }
                    }.frame(height: 120)
                    HStack { Button("Open assigned apps") { model.openLayoutApps() }.buttonStyle(QuietButtonStyle()); Spacer() }
                }.padding(.top, 12)
            }.font(.system(size: 12))
            DisclosureGroup("Automatic restore", isExpanded: $showAutomaticRestore) {
                SettingRow(title: "Restore when display reconnects", note: "Return this layout after docking, while tools are active. One automatic layout per display.") {
                    Toggle("Restore when display reconnects", isOn: Binding(get: { layout.restoreOnReconnect == true }, set: { model.setRestoreOnReconnect($0) }))
                        .labelsHidden().toggleStyle(.switch).controlSize(.small)
                }
            }.font(.system(size: 12))
            Text("Move & align brings assigned windows from visible desktops to this display’s current Space. Hidden, minimized and full-screen windows are excluded. App minimum sizes still apply. Saved automatically.").font(.system(size: 10)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }.onChange(of: model.selectedLayout) { _, _ in model.selectLayout() }
    }
}

struct LayoutActions: View {
    @Bindable var model: AppModel
    var body: some View {
        if model.layoutMode == .tiling || model.layoutMode == .setups {
            TilingActions(model: model)
        } else {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 10) {
                if model.layoutMode == .singleWindow {
                    Button("Apply gap") { model.applySingleWindowGap() }.buttonStyle(.borderedProminent).controlSize(.large)
                        .disabled(model.selectedWindow == nil)
                } else {
                    Button("Move & align") { model.applyLayout() }.buttonStyle(.borderedProminent).controlSize(.large)
                }
                Button("Undo") { model.undoLayout() }.buttonStyle(QuietButtonStyle()).disabled(!model.canUndoLayout)
                Spacer()
                Text(model.targetName).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
            }
            Text(model.layoutMessage).font(.system(size: 11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }.padding(.horizontal, 32).padding(.vertical, 15).background(Design.canvas)
            .overlay(alignment: .top) { Rectangle().fill(Design.line).frame(height: 1) }
        }
    }
}

struct SingleWindowPreview: View {
    let gap: Double
    var body: some View {
        GeometryReader { geometry in
            let area = CGRect(origin: .zero, size: geometry.size)
            let inset = min(CGFloat(gap) * 2, min(area.width, area.height) / 4)
            ZStack {
                RoundedRectangle(cornerRadius: 10).fill(Design.canvas)
                RoundedRectangle(cornerRadius: 10).strokeBorder(Design.line)
                RoundedRectangle(cornerRadius: 6)
                    .fill(Design.accent.opacity(0.14))
                    .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Design.accent.opacity(0.7)))
                    .overlay(alignment: .topLeading) {
                        HStack(spacing: 4) {
                            Circle().fill(Color.red.opacity(0.6))
                            Circle().fill(Color.yellow.opacity(0.6))
                            Circle().fill(Color.green.opacity(0.6))
                        }.frame(width: 28, height: 7).padding(9)
                    }
                    .padding(inset)
            }
        }.accessibilityLabel("Window preview with a \(Int(gap)) point gap around the usable display")
    }
}

struct LayoutGlyph: View {
    let style: LayoutStyle
    var body: some View {
        GeometryReader { geo in
            let frames = style.frames(in: CGRect(origin: .zero, size: geo.size), count: style == .grid ? 4 : 3, gap: 2)
            ForEach(frames.indices, id: \.self) { i in
                RoundedRectangle(cornerRadius: 2).fill(Design.accent.opacity(0.55))
                    .frame(width: frames[i].width, height: frames[i].height)
                    .position(x: frames[i].midX, y: geo.size.height - frames[i].midY)
            }
        }.accessibilityHidden(true)
    }
}

struct DisplayMap: View {
    let displays: [DisplayChoice]
    @Binding var selected: String
    var body: some View {
        GeometryReader { geo in
            let bounds = displays.reduce(CGRect.null) { $0.union($1.frame) }
            let scale = min(geo.size.width / max(1, bounds.width), geo.size.height / max(1, bounds.height))
            ForEach(displays) { display in
                Button { selected = display.id } label: {
                    Text("\(display.number)").font(.system(size: 11, weight: .semibold))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(selected == display.id ? Design.accent.opacity(0.2) : Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 4))
                        .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(selected == display.id ? Design.accent : Design.line))
                }.buttonStyle(.plain)
                    .frame(width: max(18, display.frame.width * scale - 4), height: max(18, display.frame.height * scale - 4))
                    .position(x: (display.frame.midX - bounds.minX) * scale, y: (bounds.maxY - display.frame.midY) * scale)
                    .accessibilityLabel("Apply to display \(display.label)")
            }
        }
    }
}

struct AppSlot: View {
    let path: String?
    let number: Int
    var compact = false
    var choose: () -> Void
    var clear: () -> Void
    @ViewState private var hovered = false
    var body: some View {
        Button(action: choose) {
            Group {
                if compact {
                    HStack(spacing: 9) { appIcon(size: 25); VStack(alignment: .leading, spacing: 3) { appName; slotNumber } }.padding(.horizontal, 7)
                } else {
                    VStack(spacing: 9) { appIcon(size: 37); appName; slotNumber }
                }
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Design.accent.opacity(hovered ? 0.085 : 0.035), in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Design.accent.opacity(hovered ? 0.5 : 0.17), style: StrokeStyle(lineWidth: 1, dash: path == nil ? [4, 4] : [])))
        }.buttonStyle(.plain).onHover { hovered = $0 }
            .accessibilityLabel("Slot \(number), \(path.map { URL(fileURLWithPath: $0).deletingPathExtension().lastPathComponent } ?? "empty"). Choose application.")
            .contextMenu { Button("Choose app…", action: choose); if path != nil { Button("Clear slot", action: clear) } }
    }
    @ViewBuilder private func appIcon(size: CGFloat) -> some View {
        if let path { Image(nsImage: NSWorkspace.shared.icon(forFile: path)).resizable().frame(width: size, height: size) }
        else { Image(systemName: "plus").font(.system(size: 18, weight: .light)).foregroundStyle(.secondary) }
    }
    private var appName: some View {
        Text(path.map { URL(fileURLWithPath: $0).deletingPathExtension().lastPathComponent } ?? "Drop an app")
            .font(.system(size: compact ? 11 : 12, weight: .medium)).lineLimit(1)
    }
    private var slotNumber: some View { Text("SLOT \(number)").font(.system(size: 8, weight: .medium)).tracking(1).foregroundStyle(.tertiary) }
}
