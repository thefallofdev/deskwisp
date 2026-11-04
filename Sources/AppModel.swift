import Cocoa
import Observation

@MainActor @Observable final class AppModel {
    var screenshotPreferences = ScreenshotPreferences.load() {
        didSet {
            if let data = try? JSONEncoder().encode(screenshotPreferences) { UserDefaults.standard.set(data, forKey: ScreenshotPreferences.key) }
            input.screenshotPreferences = screenshotPreferences
            tiling.setScreenshotBindings(screenshotPreferences.enabled ? screenshotPreferences.bindings : [])
        }
    }
    var screenshotMessage = "Choose where each shortcut sends your capture."
    var screenshotFilePreviewsReady = false
    var canRestoreScreenshotSettings = UserDefaults.standard.data(forKey: ScreenshotSystemSnapshot.key) != nil
    var preferences = Preferences.load() {
        didSet {
            if let data = try? JSONEncoder().encode(preferences.validated) { UserDefaults.standard.set(data, forKey: Preferences.key) }
            input.update(preferences.validated)
        }
    }
    var layouts: [LayoutPreset] = [LayoutPreset()] {
        didSet { if let data = try? JSONEncoder().encode(layouts) { UserDefaults.standard.set(data, forKey: "Layouts.v1") } }
    }
    var selectedLayout = 0 {
        didSet {
            if layouts.indices.contains(selectedLayout) { UserDefaults.standard.set(layouts[selectedLayout].id.uuidString, forKey: "SelectedLayout.v1") }
        }
    }
    var active = false
    var trusted = false
    var conflicts: [String] = []
    var message = "Ready when you are"
    var lastAction = "Your shortcuts are ready."
    var layoutMessage = "Choose a window on this desktop, then apply the edge gap."
    var layoutMode: LayoutPageMode = .tiling
    var canUndoLayout = false
    var singleWindowChoices: [SingleWindowChoice] = []
    var selectedWindow: WindowReference?
    var singleWindowGap = UserDefaults.standard.object(forKey: "SingleWindowGap.v1") == nil ? 20.0 : UserDefaults.standard.double(forKey: "SingleWindowGap.v1") {
        didSet { UserDefaults.standard.set(singleWindowGap, forKey: "SingleWindowGap.v1") }
    }
    var applications: [AppChoice] = []
    var displays: [DisplayChoice] = []
    var targetDisplay = "" {
        didSet {
            if layoutMode == .saved, layouts.indices.contains(selectedLayout), !targetDisplay.isEmpty { layouts[selectedLayout].displayID = targetDisplay }
        }
    }
    var targetName: String { displays.first(where: { $0.id == targetDisplay }).map { "Display \($0.number) · \($0.name)" } ?? "Display disconnected — choose another" }
    private var captured: [UUID: [WindowReference]] = [:]
    private var reconnects = DisplayReconnectTracker()
    private var pendingRestores: [UUID: (displayID: String, deadline: TimeInterval)] = [:]
    private var automaticMessages: [String] = []
    private var automaticUndoStarted = false
    private var layoutRequest = UUID()
    private var screenObserver: NSObjectProtocol?
    private var displayLabels: [NSPanel] = []
    let input = InputController()
    let arranger: WindowArranger
    let tiling: TilingController
    private var poller: Timer?
    var onStatusChange: (() -> Void)?

    init() {
        let arranger = WindowArranger()
        self.arranger = arranger
        tiling = TilingController(arranger: arranger)
        if let data = UserDefaults.standard.data(forKey: ScreenshotSystemSnapshot.key),
           let saved = try? JSONDecoder().decode(ScreenshotSystemSnapshot.self, from: data), saved.version == nil {
            let upgraded = saved.upgradingLegacyBackup(currentScreenshotTarget: ScreenshotSystem.read().screenshotTarget)
            if let encoded = try? JSONEncoder().encode(upgraded) { UserDefaults.standard.set(encoded, forKey: ScreenshotSystemSnapshot.key) }
        }
        if let data = UserDefaults.standard.data(forKey: "Layouts.v1") ?? UserDefaults(suiteName: "local.andrew.spacesnap.next")?.data(forKey: "Layouts.v1"),
           let saved = try? JSONDecoder().decode([LayoutPreset].self, from: data), !saved.isEmpty,
           saved.allSatisfy({ (2...6).contains($0.apps.count) && $0.gap.isFinite && (0...32).contains($0.gap) && $0.split.isFinite && (0.25...0.75).contains($0.split) }) { layouts = saved }
        if let savedID = UserDefaults.standard.string(forKey: "SelectedLayout.v1"), let index = layouts.firstIndex(where: { $0.id.uuidString == savedID }) { selectedLayout = index }
        displays = DisplayChoice.current()
        targetDisplay = layouts[selectedLayout].displayID ?? displays.first(where: { $0.frame.contains(NSEvent.mouseLocation) })?.id ?? displays.first?.id ?? ""
        if !singleWindowGap.isFinite || !(8...48).contains(singleWindowGap) { singleWindowGap = 20 }
        input.update(preferences)
        input.screenshotPreferences = screenshotPreferences
        tiling.setScreenshotBindings(screenshotPreferences.enabled ? screenshotPreferences.bindings : [])
        tiling.onChange = { [weak self] in
            guard let self else { return }; self.canUndoLayout = self.arranger.canUndo
            if self.tiling.running { self.cancelRestoration() }
            self.onStatusChange?()
        }
        tiling.onUndo = { [weak self] message in self?.layoutMessage = message }
        tiling.onManualMovement = { [weak self] in self?.cancelRestoration() }
        input.onScreenshot = { [weak self] in self?.screenshotMessage = $0 }
        input.onAction = { [weak self] in self?.lastAction = $0 }
        input.spaces.onUpdate = { [weak self] in self?.lastAction = $0 }
        input.onFailure = { [weak self] reason in self?.pause(); self?.message = reason; self?.onStatusChange?() }
        refresh()
        screenObserver = NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        poller = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.refresh() } }
        loadApplications()
    }

    func refresh() {
        trusted = AXIsProcessTrusted()
        screenshotFilePreviewsReady = ScreenshotSystem.read().filePreviewsReady
        input.screenshotFilePreviewsReady = screenshotFilePreviewsReady
        let connected = DisplayChoice.current()
        if displays != connected { displays = connected }
        var found: [String] = []
        let running = NSWorkspace.shared.runningApplications
        if running.contains(where: { $0.bundleIdentifier == "com.nuebling.mac-mouse-fix.helper" || $0.localizedName == "Mac Mouse Fix Helper" }) { found.append("Mac Mouse Fix") }
        if running.contains(where: { $0.bundleIdentifier == "local.andrew.spacesnap" }) { found.append("original SpaceSnap") }
        if running.contains(where: { $0.bundleIdentifier == "local.andrew.spacesnap.next" }) { found.append("SpaceSnap Next") }
        conflicts = found
        if active && (!trusted || !found.isEmpty) { pause(); message = !trusted ? "Device Control access is needed." : "Paused while \(found.joined(separator: " and ")) is running." }
        restoreReconnectedDisplays(connected)
        onStatusChange?()
    }
    func toggleActive() {
        if active { pause(); return }
        refresh()
        guard trusted else { message = "Enable Device Control access in System Settings."; return }
        guard conflicts.isEmpty else { message = "Turn off \(conflicts.joined(separator: " and ")) before starting."; return }
        guard input.start() else { message = "macOS could not connect input controls. Check access, then reopen the app."; return }
        active = true; tiling.setToolsActive(true); message = "Your tools are active"; onStatusChange?()
    }
    func pause() { input.stop(); active = false; tiling.setToolsActive(false); cancelRestoration(); message = "Paused — normal mouse input is restored"; onStatusChange?() }

    func setScreenshotControls(_ enabled: Bool) {
        if enabled {
            if let problem = screenshotPreferences.problem { screenshotMessage = problem; return }
            if !canRestoreScreenshotSettings {
                guard let data = try? JSONEncoder().encode(ScreenshotSystem.read()) else { return }
                UserDefaults.standard.set(data, forKey: ScreenshotSystemSnapshot.key)
                canRestoreScreenshotSettings = true
            }
            guard ScreenshotSystem.prepareFilePreviews() else { screenshotMessage = "Couldn’t update macOS screenshot settings. Your shortcut overrides are still off."; return }
            screenshotPreferences.enabled = true
            screenshotMessage = "Ready: clipboard captures skip files and thumbnails. File captures keep the macOS editor."
        } else {
            screenshotPreferences.enabled = false
            screenshotMessage = "Shortcut overrides are off. macOS file captures and thumbnails remain available."
        }
        refresh()
    }
    func editScreenshotBinding(_ binding: ScreenshotBinding) {
        var updated = screenshotPreferences
        guard let index = updated.bindings.firstIndex(where: { $0.kind == binding.kind }) else { return }
        updated.bindings[index] = binding
        if let problem = updated.problem { screenshotMessage = problem; return }
        screenshotPreferences = updated
        screenshotMessage = "\(binding.kind.title): \(binding.shortcut.title) → \(binding.output.title)."
    }
    func recommendedScreenshots() {
        screenshotPreferences.bindings = ScreenshotBinding.defaults
        setScreenshotControls(true)
    }
    func restoreScreenshotSettings() {
        guard let data = UserDefaults.standard.data(forKey: ScreenshotSystemSnapshot.key),
              let snapshot = try? JSONDecoder().decode(ScreenshotSystemSnapshot.self, from: data),
              ScreenshotSystem.write(snapshot) else { screenshotMessage = "Couldn’t restore the previous macOS screenshot settings."; return }
        screenshotPreferences.enabled = false
        UserDefaults.standard.removeObject(forKey: ScreenshotSystemSnapshot.key)
        canRestoreScreenshotSettings = false
        screenshotMessage = "Previous macOS screenshot settings restored. DeskWisp’s screenshot overrides are off."
        refresh()
    }
    func useMacScreenshotDefaults() {
        guard ScreenshotSystem.prepareFilePreviews() else { screenshotMessage = "Couldn’t restore macOS file captures."; return }
        screenshotPreferences.enabled = false
        screenshotMessage = "macOS behavior restored: screenshots save as files with an editable thumbnail. Your save folder is unchanged."
        refresh()
    }

    private func cancelRestoration() {
        layoutRequest = UUID()
        reconnects.cancelPending()
        pendingRestores.removeAll()
        automaticMessages.removeAll()
        automaticUndoStarted = false
    }

    func setRestoreOnReconnect(_ enabled: Bool) {
        guard layouts.indices.contains(selectedLayout) else { return }
        cancelRestoration()
        if enabled {
            guard !targetDisplay.isEmpty else { layoutMessage = "Choose a display first."; return }
            layouts[selectedLayout].displayID = targetDisplay
            for index in layouts.indices where index != selectedLayout && layouts[index].displayID == targetDisplay {
                layouts[index].restoreOnReconnect = false
            }
        }
        layouts[selectedLayout].restoreOnReconnect = enabled
        layoutMessage = enabled ? "This layout will return when its display reconnects while tools are active. Move & align also works any time." : "Automatic restore is off for this layout. Use Move & align whenever you need it."
    }

    private func restoreReconnectedDisplays(_ connected: [DisplayChoice]) {
        let now = ProcessInfo.processInfo.systemUptime
        let ids = Set(connected.map(\.id))
        let returned = reconnects.update(connected, enabled: active && trusted && !tiling.running, now: now)
        guard active && trusted && !tiling.running else { pendingRestores.removeAll(); return }
        if !returned.isEmpty {
            if pendingRestores.isEmpty { automaticMessages.removeAll(); automaticUndoStarted = false }
            for layout in layouts where layout.restoreOnReconnect == true {
                if let id = layout.displayID, returned.contains(id) {
                    pendingRestores[layout.id] = (id, now + 12)
                }
            }
        }
        pendingRestores = pendingRestores.filter { ids.contains($0.value.displayID) }
        guard reconnects.isSettled(at: now) else { return }
        // Iterate in saved order for consistent reporting; matching never relies
        // on that order to choose windows or resolve competing automatic layouts.
        for layout in layouts {
            guard let pending = pendingRestores[layout.id] else { continue }
            guard layout.restoreOnReconnect == true, layout.displayID == pending.displayID,
                  let screen = DisplayChoice.screen(id: pending.displayID) else {
                pendingRestores.removeValue(forKey: layout.id); continue
            }
            if AutomaticLayouts.conflicts(layout, in: layouts, connected: ids) {
                automaticMessages.append("\(layout.name): another automatic layout shares its display or apps. Turn off restore on one of them.")
                pendingRestores.removeValue(forKey: layout.id)
                continue
            }
            let result = arranger.apply(layout, screen: screen, captured: captured[layout.id], preservingUndo: automaticUndoStarted)
            if result.attemptedMove { automaticUndoStarted = true }
            if !result.windows.isEmpty { captured[layout.id] = result.windows.map(\.reference) }
            canUndoLayout = arranger.canUndo
            if result.retryable && now < pending.deadline {
                layoutMessage = "Waiting for \(layout.name)’s windows after reconnecting."
                continue
            }
            pendingRestores.removeValue(forKey: layout.id)
            automaticMessages.append("\(layout.name): \(result.message)")
        }
        if pendingRestores.isEmpty && !automaticMessages.isEmpty {
            layoutMessage = automaticMessages.joined(separator: " ")
            automaticMessages.removeAll()
        }
    }
    func openPrivacy() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
        // macOS 27 renamed this pane, but kept the Accessibility privacy anchor.
        let url = URL(string: "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_Accessibility")!
        NSWorkspace.shared.open(url)
    }
    func loadApplications() {
        var urls: [URL] = []
        for path in ["/Applications", "/System/Applications", "/System/Applications/Utilities"] {
            if let contents = try? FileManager.default.contentsOfDirectory(at: URL(fileURLWithPath: path), includingPropertiesForKeys: nil) {
                urls += contents.filter { $0.pathExtension == "app" }
            }
        }
        applications = Array(Set(urls)).map { AppChoice(url: $0) }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
    func chooseApp(slot: Int) {
        let panel = NSOpenPanel(); panel.canChooseFiles = true; panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false; panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.title = "Choose an application"; panel.prompt = "Assign app"; panel.allowedContentTypes = [.applicationBundle]
        panel.begin { [weak self] response in
            MainActor.assumeIsolated { if response == .OK, let url = panel.url { self?.assign(url: url, slot: slot) } }
        }
    }
    func assign(url: URL, slot: Int) {
        guard layouts.indices.contains(selectedLayout), layouts[selectedLayout].apps.indices.contains(slot),
              url.isFileURL, url.pathExtension.lowercased() == "app", Bundle(url: url)?.bundleIdentifier != nil else { layoutMessage = "Drop an application (.app) into this slot."; return }
        captured.removeValue(forKey: layouts[selectedLayout].id)
        layouts[selectedLayout].apps[slot] = url.path
        layoutMessage = "\(url.deletingPathExtension().lastPathComponent) assigned to slot \(slot + 1)."
    }
    func newLayout() {
        var preset = LayoutPreset(); preset.name = "New layout"; preset.apps = [nil, nil, nil]
        layouts.append(preset); selectedLayout = layouts.count - 1
    }
    private func screenForSelection() -> NSScreen? {
        DisplayChoice.screen(id: targetDisplay)
    }
    func selectLayout() {
        if let saved = layouts[selectedLayout].displayID { targetDisplay = saved }
        else { layouts[selectedLayout].displayID = targetDisplay }
        layoutMessage = "Choose a saved layout, then Move & align. Undo is available."
    }
    func clearSlot(_ slot: Int) {
        captured.removeValue(forKey: layouts[selectedLayout].id)
        layouts[selectedLayout].apps[slot] = nil
    }
    func resizeSlots(_ count: Int) {
        captured.removeValue(forKey: layouts[selectedLayout].id)
        while layouts[selectedLayout].apps.count < count { layouts[selectedLayout].apps.append(nil) }
        while layouts[selectedLayout].apps.count > count { layouts[selectedLayout].apps.removeLast() }
    }
    func detectLayout() {
        guard trusted else { layoutMessage = "Enable Device Control access to detect windows."; return }
        guard let screen = screenForSelection() else { layoutMessage = "That display is disconnected. Choose a connected display."; return }
        let windows = arranger.scan(screen: screen, exposedOnly: true)
        guard let match = LayoutDetection.match(windows.map(\.frame), in: screen.visibleFrame) else {
            layoutMessage = "Found \(windows.count) visible, resizable windows on \(targetName). Show 2–6 windows, then try again."
            return
        }
        var preset = LayoutPreset()
        preset.name = "Current desk"
        preset.style = match.style; preset.focusShare = match.split; preset.displayID = targetDisplay
        let ordered = match.order.map { windows[$0] }
        preset.apps = ordered.map { $0.path }
        layouts.append(preset); selectedLayout = layouts.count - 1; captured[preset.id] = ordered.map(\.reference)
        let confidence = match.error < 0.025 ? "Detected" : "Suggested"
        layoutMessage = "\(confidence) \(match.style.title.lowercased()) with \(windows.count) windows on \(targetName). Check the preview, then Move & align. Nothing has moved yet."
    }
    func identifyDisplays() {
        for panel in displayLabels { panel.orderOut(nil) }
        displayLabels.removeAll()
        for (index, screen) in NSScreen.screens.enumerated() {
            let panel = NSPanel(contentRect: CGRect(x: 0, y: 0, width: 360, height: 170), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            panel.isOpaque = false; panel.backgroundColor = .clear; panel.hasShadow = true
            panel.level = .floating; panel.ignoresMouseEvents = true
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            let material = NSVisualEffectView(frame: panel.contentView!.bounds)
            material.material = .hudWindow; material.state = .active; material.wantsLayer = true; material.layer?.cornerRadius = 24
            let text = NSTextField(labelWithString: "\(index + 1)\n\(screen.localizedName)")
            text.alignment = .center; text.font = .systemFont(ofSize: 30, weight: .semibold)
            text.frame = CGRect(x: 16, y: 34, width: 328, height: 104)
            material.addSubview(text); panel.contentView = material
            panel.setFrameOrigin(CGPoint(x: screen.visibleFrame.midX - 180, y: screen.visibleFrame.midY - 85))
            panel.orderFrontRegardless(); displayLabels.append(panel)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { [weak self] in
            for panel in self?.displayLabels ?? [] { panel.orderOut(nil) }
            self?.displayLabels.removeAll()
        }
    }
    func applyLayout() {
        cancelRestoration()
        tiling.pause()
        guard let screen = screenForSelection() else { layoutMessage = "That display is disconnected. Choose a connected display."; return }
        let preset = layouts[selectedLayout]
        let request = layoutRequest
        Task {
            await arranger.prepareForManualLayout()
            guard layoutRequest == request else { return }
            let result = arranger.apply(preset, screen: screen, captured: captured[preset.id])
            if !result.windows.isEmpty { captured[preset.id] = result.windows.map(\.reference) }
            layoutMessage = result.message; canUndoLayout = arranger.canUndo
        }
    }
    func refreshSingleWindows() {
        guard trusted else { singleWindowChoices = []; selectedWindow = nil; layoutMessage = "Enable Device Control access to find windows."; return }
        guard let screen = screenForSelection() else { singleWindowChoices = []; selectedWindow = nil; layoutMessage = "That display is disconnected. Choose a connected display."; return }
        let windows = arranger.scan(screen: screen, exposedOnly: false)
        let grouped = Dictionary(grouping: windows, by: \.path)
        singleWindowChoices = windows.map { window in
            let name = URL(fileURLWithPath: window.path).deletingPathExtension().lastPathComponent
            let peers = (grouped[window.path] ?? []).sorted { $0.id < $1.id }
            let number = peers.firstIndex(where: { $0.id == window.id }).map { $0 + 1 } ?? 1
            let suffix = peers.count > 1 ? " · Window \(number)" : ""
            return SingleWindowChoice(id: window.reference, name: name + suffix)
        }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        if !singleWindowChoices.contains(where: { $0.id == selectedWindow }) { selectedWindow = nil }
        layoutMessage = singleWindowChoices.isEmpty
            ? "No adjustable windows on this display’s current desktop. Open a regular app window, then refresh."
            : "Choose a window and apply the edge gap. Undo is available."
    }
    func applySingleWindowGap() {
        cancelRestoration()
        tiling.pause()
        guard let screen = screenForSelection() else { layoutMessage = "That display is disconnected. Choose a connected display."; return }
        guard let selectedWindow else { layoutMessage = "Choose a window first."; return }
        let gap = singleWindowGap
        let request = layoutRequest
        Task {
            await arranger.prepareForManualLayout()
            guard layoutRequest == request else { return }
            layoutMessage = arranger.insetWindow(selectedWindow, on: screen, gap: gap)
            canUndoLayout = arranger.canUndo
        }
    }
    func undoLayout() { cancelRestoration(); tiling.undo(); layoutMessage = tiling.status; canUndoLayout = arranger.canUndo }
    func openLayoutApps() {
        for path in layouts[selectedLayout].apps.compactMap({ $0 }) { NSWorkspace.shared.open(URL(fileURLWithPath: path)) }
        layoutMessage = "Show the assigned windows on visible desktops, then choose Move & align to bring them to the selected display."
    }
}
