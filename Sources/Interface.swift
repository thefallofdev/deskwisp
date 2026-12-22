import SwiftUI
import AppKit

// Use the property-wrapper form. The macOS 27 Command Line Tools SDK also exports
// a same-named State macro, but does not ship its SwiftUIMacros compiler plugin.
typealias ViewState<Value> = SwiftUI.State<Value>

enum ToolPage: String, CaseIterable, Identifiable {
    case windows = "Windows", setups = "Setups", mouse = "Mouse", general = "General"
    var id: String { rawValue }
    var icon: String { switch self { case .windows: "rectangle.split.2x1"; case .setups: "display"; case .mouse: "computermouse"; case .general: "slider.horizontal.3" } }
}

struct RootView: View {
    @Bindable var model: AppModel
    @ViewState private var page: ToolPage
    init(model: AppModel, initialPage: ToolPage = .windows) {
        self.model = model
        _page = ViewState(wrappedValue: initialPage)
    }

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            Rectangle().fill(Design.edge).frame(width: 1)
            VStack(spacing: 0) {
                // The controls sit below the title bar, which keeps its own clicks.
                HStack(spacing: 12) {
                    Text(page.rawValue).font(.system(size: 14, weight: .semibold)).foregroundStyle(Design.text).accessibilityAddTraits(.isHeader)
                    Spacer()
                    if page == .windows {
                        Toggle(isOn: Binding(get: { model.tiling.preferences.enabled }, set: { model.tiling.setEnabled($0) })) {
                            Text("Automatic tiling").font(.system(size: 13)).foregroundStyle(Design.muted)
                        }.toggleStyle(WispToggleStyle())
                    }
                }.padding(.horizontal, 24).padding(.top, 22).frame(height: 62)
                Rectangle().fill(Design.edge).frame(height: 1)
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        if !model.trusted { accessNeeded } else if !model.conflicts.isEmpty { conflict }
                        switch page {
                        case .windows: TilingSettingsView(model: model)
                        case .setups: TilingSetupsView(controller: model.tiling)
                        case .mouse: MouseSettings(model: model)
                        case .general: GeneralSettings(model: model)
                        }
                    }.frame(maxWidth: 720, alignment: .leading).padding(.horizontal, 40).padding(.vertical, 22).frame(maxWidth: .infinity)
                }
            }
        }
        .background(Design.canvas).foregroundStyle(Design.text).tint(Design.accent)
        .ignoresSafeArea().frame(minWidth: 760, minHeight: 520)
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(ToolPage.allCases) { item in
                Button { page = item } label: {
                    HStack(spacing: 11) {
                        Image(systemName: item.icon).font(.system(size: 13)).frame(width: 18)
                        Text(item.rawValue).font(.system(size: 13.5))
                    }.foregroundStyle(page == item ? Design.text : Design.muted)
                }.buttonStyle(RowButtonStyle(selected: page == item, height: 33)).accessibilityAddTraits(page == item ? .isSelected : [])
            }
            Spacer()
            HStack(spacing: 9) {
                Circle().fill(model.active ? Design.good : Design.dim).frame(width: 6, height: 6)
                Text(model.active ? "Active" : "Paused").font(.system(size: 12.5)).foregroundStyle(Design.muted)
                Spacer()
                Button { model.toggleActive() } label: { Image(systemName: model.active ? "pause" : "play.fill").font(.system(size: 12)).foregroundStyle(Design.muted).frame(width: 26, height: 26).contentShape(Rectangle()) }
                    .buttonStyle(.plain).help(model.active ? "Pause everything" : "Start tools").accessibilityLabel(model.active ? "Pause everything" : "Start tools")
            }.padding(.leading, 11).padding(.trailing, 4)
        }.padding(.horizontal, 10).padding(.top, 56).padding(.bottom, 12).frame(width: 188)
    }

    private var accessNeeded: some View {
        SettingsGroup {
            SettingRow(title: "Device Control is off", note: "Your mouse and windows work as normal until it is on.") {
                Button("Set up access") { model.openPrivacy() }.buttonStyle(FilledButtonStyle())
            }
        }
    }
    private var conflict: some View {
        SettingsGroup {
            SettingRow(title: "Paused for \(model.conflicts.joined(separator: " and "))", note: "Two apps can’t control one mouse. DeskWisp resumes when it quits.") {
                StatusLabel("Needs you", .warning)
            }
        }
    }
}

// MARK: Mouse

struct MouseSettings: View {
    @Bindable var model: AppModel
    private enum Feel: Hashable { case native, preset(ScrollFeel), custom }
    private enum Reverse: String, Hashable { case off = "Off", vertical = "Vertical", horizontal = "Horizontal", both = "Both" }

    var body: some View {
        SettingsSection("Buttons") {
            SettingsGroup {
                SettingRow(title: "Use mouse buttons") { Switch("Use mouse buttons", isOn: $model.preferences.mouseEnabled) }
                ForEach(Array(model.preferences.bindings.enumerated()), id: \.element.id) { index, binding in
                    SettingRow(title: binding.label, symbol: "computermouse") {
                        if binding.action == .back || binding.action == .forward {
                            Text("Browsers and Finder").font(.system(size: 12)).foregroundStyle(Design.muted)
                        }
                        SelectMenu(title: binding.label, options: MouseAction.allCases.map { .init(value: $0, name: $0.title, symbol: $0.symbol) },
                                   selection: $model.preferences.bindings[index].action, width: 164)
                    }.disabled(!model.preferences.mouseEnabled)
                }
            }
            HStack(alignment: .firstTextBaseline) {
                FootNote("Back and Forward are sent only where they mean that. Other apps get the real button.")
                Spacer(minLength: 12)
                if model.preferences.bindings != MouseBinding.defaults {
                    Button("Restore defaults") { model.preferences.bindings = MouseBinding.defaults }.buttonStyle(.plain).font(.system(size: 12)).foregroundStyle(Design.muted)
                }
            }
        }
        SettingsSection("Scroll wheel") {
            SettingsGroup {
                SettingRow(title: "Feel") { Segments("Feel", options: feelOptions, selection: feel) }
                SettingRow(title: "Speed") { slider("Speed", value: scroll(\.scrollSpeed), in: 0.25...3, text: String(format: "%.2g×", model.preferences.scrollSpeed)) }
                SettingRow(title: "Glide") {
                    slider("Glide", value: scroll(\.smoothness), in: 0.025...0.12, text: model.preferences.smoothness < 0.05 ? "Short" : (model.preferences.smoothness < 0.085 ? "Medium" : "Long"))
                }.disabled(feel.wrappedValue == .native)
                SettingRow(title: "Reverse direction") {
                    Segments("Reverse direction", options: [Reverse.off, .vertical, .horizontal, .both].map { ($0, $0.rawValue) }, selection: reverse)
                }
            }
            FootNote("Trackpads keep native scrolling. Click or type to stop a glide.")
        }
        SettingsSection("Spaces") {
            SettingsGroup {
                SettingRow(title: "Instant switching", note: "On the display under your pointer.") {
                    if model.preferences.spacesEnabled && model.active { StatusLabel(model.spacesResting ? "Resting" : "Working", model.spacesResting ? .warning : .good) }
                    Switch("Instant switching", isOn: $model.preferences.spacesEnabled)
                }
                SettingRow(title: "Include keyboard shortcuts", note: "Your macOS Space shortcuts switch the same way.") {
                    Switch("Include keyboard shortcuts", isOn: $model.preferences.keyboardSpaces)
                }.disabled(!model.preferences.spacesEnabled)
            }
        }
    }

    private var feelOptions: [(value: Feel, name: String)] {
        [(.native, "Native")] + ScrollFeel.allCases.map { (.preset($0), $0.rawValue) }
    }
    private var feel: Binding<Feel> {
        Binding(get: {
            let value = model.preferences
            guard value.scrollEnabled, value.smoothScroll else { return .native }
            return ScrollFeel.allCases.first { $0.speed == value.scrollSpeed && $0.response == value.smoothness }.map(Feel.preset) ?? .custom
        }, set: { choice in
            switch choice {
            case .native: model.preferences.scrollEnabled = true; model.preferences.smoothScroll = false; model.preferences.scrollSpeed = 1
            case .preset(let preset): model.preferences.useScrollPreset(preset)
            case .custom: break
            }
        })
    }
    /// Changing any detail turns wheel handling on, so the control always acts.
    private func scroll(_ key: WritableKeyPath<Preferences, Double>) -> Binding<Double> {
        Binding(get: { model.preferences[keyPath: key] }, set: { var value = model.preferences; value[keyPath: key] = $0; enableScroll(&value); model.preferences = value })
    }
    private func enableScroll(_ value: inout Preferences) {
        if !value.scrollEnabled { value.scrollEnabled = true; value.smoothScroll = false }
    }
    private var reverse: Binding<Reverse> {
        Binding(get: {
            switch (model.preferences.reverseVertical, model.preferences.reverseHorizontal) { case (false, false): .off; case (true, false): .vertical; case (false, true): .horizontal; case (true, true): .both }
        }, set: { choice in
            var value = model.preferences
            value.reverseVertical = choice == .vertical || choice == .both
            value.reverseHorizontal = choice == .horizontal || choice == .both
            enableScroll(&value)
            model.preferences = value
        })
    }
    private func slider(_ title: String, value: Binding<Double>, in range: ClosedRange<Double>, text: String) -> some View {
        HStack(spacing: 12) {
            Text(text).font(.system(size: 12.5)).monospacedDigit().foregroundStyle(Design.muted)
            Slider(value: value, in: range).controlSize(.small).frame(width: 170).accessibilityLabel(title).accessibilityValue(text)
        }
    }
}

// MARK: General

struct GeneralSettings: View {
    @Bindable var model: AppModel
    var expandShortcuts = false
    @ViewState private var showShortcuts = false

    var body: some View {
        SettingsSection("Startup") {
            SettingsGroup {
                SettingRow(title: "Start at login", note: model.loginNote) {
                    if model.loginNeedsApproval { Button("Open Login Items") { model.openLoginItems() }.buttonStyle(QuietButtonStyle()) }
                    Switch("Start at login", isOn: Binding(get: { model.startsAtLogin }, set: { model.setStartsAtLogin($0) }))
                }
            }
        }
        SettingsSection("Health") {
            SettingsGroup {
                SettingRow(title: "Device Control") {
                    if model.trusted { StatusLabel("Allowed", .good) } else { Button("Set up access") { model.openPrivacy() }.buttonStyle(QuietButtonStyle()) }
                }
                SettingRow(title: "Mouse input", note: model.active ? "Resumes by itself if macOS interrupts it." : model.message) {
                    StatusLabel(model.active ? "Working" : "Paused", model.active ? .good : .neutral)
                }
                SettingRow(title: "Instant Spaces", note: model.spacesResting ? "The normal macOS switch is used for a moment." : "") {
                    if !model.preferences.spacesEnabled { StatusLabel("Off", .neutral) }
                    else if !model.active { StatusLabel("Paused", .neutral) }
                    else { StatusLabel(model.spacesResting ? "Resting" : "Working", model.spacesResting ? .warning : .good) }
                }
                SettingRow(title: "Other mouse apps") {
                    StatusLabel(model.conflicts.isEmpty ? "None running" : model.conflicts.joined(separator: ", "), model.conflicts.isEmpty ? .neutral : .warning)
                }
            }
        }
        SettingsSection("Keyboard") {
            SettingsGroup {
                SettingRow(title: "Window shortcuts") {
                    Switch("Window shortcuts", isOn: Binding(get: { model.tiling.preferences.keyboardEnabled }, set: { model.tiling.preferences.keyboardEnabled = $0 }))
                }
                ExpandingRow(title: "Edit shortcuts", value: "\(model.tiling.shortcutPreferences.bindings.filter { $0.shortcut != nil }.count) set", isExpanded: $showShortcuts) {
                    TilingShortcutGuide(controller: model.tiling)
                }
            }
        }
        SettingsSection("Settings file") {
            SettingsGroup {
                SettingRow(title: "Back up or move to another Mac", note: model.settingsMessage) {
                    Button("Export…") { model.exportSettings() }.buttonStyle(QuietButtonStyle())
                    Button("Import…") { model.importSettings() }.buttonStyle(QuietButtonStyle())
                }
            }
        }
        FootNote("DeskWisp \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "") · Everything stays on this Mac.")
            .onAppear { if expandShortcuts { showShortcuts = true } }
    }
}
