import AppKit
import ServiceManagement

enum LoginItem {
    private static let offeredKey = "LoginItemOffered"
    static var enabled: Bool { SMAppService.mainApp.status == .enabled }
    static var needsApproval: Bool { SMAppService.mainApp.status == .requiresApproval }
    /// Builds run from a project folder must not become login items.
    static var available: Bool { Bundle.main.bundlePath.contains("/Applications/") }

    static func set(_ enabled: Bool) throws {
        UserDefaults.standard.set(true, forKey: offeredKey)
        if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
    }
    /// On once by default. Turning it off is never overridden.
    static func enableOnce() {
        guard available, !UserDefaults.standard.bool(forKey: offeredKey) else { return }
        try? set(true)
    }
    static func openSettings() { SMAppService.openSystemSettingsLoginItems() }

    /// Readable only while macOS delivers the launch event.
    static var launchedAtLogin: Bool {
        guard let event = NSAppleEventManager.shared().currentAppleEvent, event.eventID == kAEOpenApplication else { return false }
        return event.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
    }
}
