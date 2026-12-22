import Foundation

// DeskWisp no longer handles screenshots. Older versions changed three macOS
// capture settings and kept a backup, which is put back once after updating.
// A nil value means the key was absent, so restoring removes our override.
struct ScreenshotSystemSnapshot: Codable, Equatable {
    var target: String?
    var thumbnail: Bool?
    var screenshotTarget: String? = nil
    var version: Int? = 2
    static let key = "ScreenshotSystemSnapshot.v1"
    /// What older versions wrote. Anything else is the user's own later choice.
    static let applied = Self(target: "file", thumbnail: true, screenshotTarget: "file")

    /// The settings to put back, or nil to leave macOS as it is.
    func restoring(over current: Self) -> Self? {
        // The first version never touched the separate screenshot destination.
        if version == nil {
            guard current.target == "file", current.thumbnail == true else { return nil }
            return .init(target: target, thumbnail: thumbnail, screenshotTarget: current.screenshotTarget)
        }
        return current == Self.applied ? self : nil
    }
}

enum ScreenshotRetirement {
    private static let domain = "com.apple.screencapture" as CFString

    static func restoreMacSettings(defaults: UserDefaults = .standard) {
        guard let data = defaults.data(forKey: ScreenshotSystemSnapshot.key) else { return }
        guard let saved = try? JSONDecoder().decode(ScreenshotSystemSnapshot.self, from: data), let previous = saved.restoring(over: read()) else {
            defaults.removeObject(forKey: ScreenshotSystemSnapshot.key); return
        }
        // Keep the backup for the next launch if macOS refuses the change.
        if write(previous) { defaults.removeObject(forKey: ScreenshotSystemSnapshot.key) }
    }
    private static func read() -> ScreenshotSystemSnapshot {
        CFPreferencesAppSynchronize(domain)
        return .init(target: CFPreferencesCopyAppValue("target" as CFString, domain) as? String,
                     thumbnail: CFPreferencesCopyAppValue("show-thumbnail" as CFString, domain) as? Bool,
                     screenshotTarget: CFPreferencesCopyAppValue("target-screenshot" as CFString, domain) as? String)
    }
    private static func write(_ snapshot: ScreenshotSystemSnapshot) -> Bool {
        CFPreferencesSetAppValue("target" as CFString, snapshot.target as CFPropertyList?, domain)
        CFPreferencesSetAppValue("show-thumbnail" as CFString, snapshot.thumbnail as CFPropertyList?, domain)
        CFPreferencesSetAppValue("target-screenshot" as CFString, snapshot.screenshotTarget as CFPropertyList?, domain)
        guard CFPreferencesAppSynchronize(domain) else { return false }
        // SystemUIServer listens for this to refresh its capture preferences.
        DistributedNotificationCenter.default().postNotificationName(Notification.Name("com.apple.screencapture.prefschanged"), object: nil, userInfo: nil, deliverImmediately: true)
        let actual = read()
        return actual.target == snapshot.target && actual.thumbnail == snapshot.thumbnail && actual.screenshotTarget == snapshot.screenshotTarget
    }
}
