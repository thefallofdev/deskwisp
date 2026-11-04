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
    var active = false
    var trusted = false
    var conflicts: [String] = []
    var message = "Ready when you are"
    var lastAction = "Your shortcuts are ready."
    var layoutMode: LayoutPageMode = .tiling
    var displays: [DisplayChoice] = []
    var targetDisplay = ""
    var targetName: String { displays.first(where: { $0.id == targetDisplay }).map { "Display \($0.number) · \($0.name)" } ?? "Display disconnected — choose another" }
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
        displays = DisplayChoice.current()
        targetDisplay = displays.first(where: { $0.frame.contains(NSEvent.mouseLocation) })?.id ?? displays.first?.id ?? ""
        input.update(preferences)
        input.screenshotPreferences = screenshotPreferences
        tiling.setScreenshotBindings(screenshotPreferences.enabled ? screenshotPreferences.bindings : [])
        tiling.onChange = { [weak self] in self?.onStatusChange?() }
        input.onScreenshot = { [weak self] in self?.screenshotMessage = $0 }
        input.onAction = { [weak self] in self?.lastAction = $0 }
        input.spaces.onUpdate = { [weak self] in self?.lastAction = $0 }
        input.onFailure = { [weak self] reason in self?.pause(); self?.message = reason; self?.onStatusChange?() }
        refresh()
        screenObserver = NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        poller = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.refresh() } }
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
    func pause() { input.stop(); active = false; tiling.setToolsActive(false); message = "Paused — normal mouse input is restored"; onStatusChange?() }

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

    func openPrivacy() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
        // macOS 27 renamed this pane, but kept the Accessibility privacy anchor.
        let url = URL(string: "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_Accessibility")!
        NSWorkspace.shared.open(url)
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
}
