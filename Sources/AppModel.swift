import Cocoa
import Observation
import UniformTypeIdentifiers

@MainActor @Observable final class AppModel {
    var preferences = Preferences.load() {
        didSet {
            if let data = try? JSONEncoder().encode(preferences.validated) { UserDefaults.standard.set(data, forKey: Preferences.key) }
            input.update(preferences.validated)
        }
    }
    var active = false
    var trusted = false
    var spacesResting = false
    var conflicts: [String] = []
    var message = "Ready when you are"
    var displays: [DisplayChoice] = []
    var targetDisplay = ""
    var startsAtLogin = false
    var loginNeedsApproval = false
    var loginNote = "Quiet in the menu bar, with your tools on."
    var settingsMessage = ""
    private var screenObserver: NSObjectProtocol?
    let input = InputController()
    let arranger: WindowArranger
    let tiling: TilingController
    private var poller: Timer?
    /// Set when DeskWisp paused itself, so it can carry on once the cause clears.
    private var resumesWhenReady = false
    var onStatusChange: (() -> Void)?
    var onNeedsPermission: (() -> Void)?

    init() {
        let arranger = WindowArranger()
        self.arranger = arranger
        tiling = TilingController(arranger: arranger)
        ScreenshotRetirement.restoreMacSettings()
        displays = DisplayChoice.current()
        targetDisplay = displays.first(where: { $0.frame.contains(NSEvent.mouseLocation) })?.id ?? displays.first?.id ?? ""
        input.update(preferences)
        tiling.onChange = { [weak self] in self?.onStatusChange?() }
        input.onFailure = { [weak self] reason in self?.pause(); self?.message = reason; self?.onStatusChange?() }
        input.spaces.onUpdate = { [weak self] _ in self?.updateSpacesHealth() }
        refresh()
        screenObserver = NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        poller = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.refresh() } }
    }

    func refresh() {
        let allowed = AXIsProcessTrusted()
        if trusted != allowed { trusted = allowed }
        updateSpacesHealth()
        let connected = DisplayChoice.current()
        if displays != connected { displays = connected }
        if !connected.isEmpty, !connected.contains(where: { $0.id == targetDisplay }) { targetDisplay = connected[0].id }
        var found: [String] = []
        let running = NSWorkspace.shared.runningApplications
        if running.contains(where: { $0.bundleIdentifier == "com.nuebling.mac-mouse-fix.helper" || $0.localizedName == "Mac Mouse Fix Helper" }) { found.append("Mac Mouse Fix") }
        if running.contains(where: { $0.bundleIdentifier == "local.andrew.spacesnap" }) { found.append("original SpaceSnap") }
        if running.contains(where: { $0.bundleIdentifier == "local.andrew.spacesnap.next" }) { found.append("SpaceSnap Next") }
        if conflicts != found { conflicts = found }
        if active && (!trusted || !found.isEmpty) {
            pause(); resumesWhenReady = true
            message = !trusted ? "Device Control access is needed." : "Paused while \(found.joined(separator: " and ")) is running."
        } else if resumesWhenReady, !active, trusted, found.isEmpty { start() }
        onStatusChange?()
    }
    private func updateSpacesHealth() { let resting = input.spaces.resting; if spacesResting != resting { spacesResting = resting } }

    func toggleActive() {
        if active { pause(); return }
        refresh()
        guard trusted else { message = "Allow Device Control to start your tools."; onNeedsPermission?(); return }
        start()
    }
    func start() {
        guard !active, trusted else { return }
        resumesWhenReady = true
        guard conflicts.isEmpty else { message = "Turn off \(conflicts.joined(separator: " and ")) before starting."; return }
        guard input.start() else {
            resumesWhenReady = false
            message = "macOS could not connect input controls. Check access, then reopen the app."; return
        }
        active = true; tiling.setToolsActive(true); message = "Your tools are active"; onStatusChange?()
    }
    func pause() {
        resumesWhenReady = false
        input.stop(); active = false; tiling.setToolsActive(false); message = "Normal mouse input is restored."; onStatusChange?()
    }
    func openPrivacy() {
        if AXIsProcessTrusted() { PermissionGuide.openSettingsPane() } else { onNeedsPermission?() }
    }

    // MARK: Login

    func refreshLogin() {
        startsAtLogin = LoginItem.enabled || LoginItem.needsApproval
        loginNeedsApproval = LoginItem.needsApproval
        loginNote = loginNeedsApproval ? "macOS needs you to allow it in Login Items." : "Quiet in the menu bar, with your tools on."
    }
    func setStartsAtLogin(_ enabled: Bool) {
        do { try LoginItem.set(enabled); refreshLogin() } catch { refreshLogin(); loginNote = "macOS didn’t accept that change. \(error.localizedDescription)" }
    }
    func openLoginItems() { LoginItem.openSettings() }

    // MARK: Settings file

    func exportSettings() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]; panel.nameFieldStringValue = "DeskWisp settings.json"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let file = SettingsFile(mouse: preferences, tiling: tiling.preferences, shortcuts: tiling.shortcutPreferences, setups: tiling.setups)
            try file.encoded().write(to: url, options: .atomic)
            settingsMessage = "Saved to \(url.lastPathComponent)."
        } catch { settingsMessage = "Couldn’t save the file. \(error.localizedDescription)" }
    }
    func importSettings() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]; panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let file = try SettingsFile.read(Data(contentsOf: url))
            preferences = file.mouse
            var imported = file.tiling
            // Importing must not start moving windows by itself.
            imported.enabled = tiling.preferences.enabled
            tiling.preferences = imported
            tiling.shortcutPreferences = file.shortcuts
            if !tiling.capturingSetup { tiling.setups = file.merging(into: tiling.setups) }
            settingsMessage = "Imported \(url.lastPathComponent)."
        } catch { settingsMessage = error.localizedDescription }
    }
}
