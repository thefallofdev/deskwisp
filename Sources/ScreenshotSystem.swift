import Cocoa

enum ScreenshotSystem {
    private static let domain = "com.apple.screencapture" as CFString
    static func read() -> ScreenshotSystemSnapshot {
        CFPreferencesAppSynchronize(domain)
        return .init(target: CFPreferencesCopyAppValue("target" as CFString, domain) as? String,
                     thumbnail: CFPreferencesCopyAppValue("show-thumbnail" as CFString, domain) as? Bool,
                     screenshotTarget: CFPreferencesCopyAppValue("target-screenshot" as CFString, domain) as? String)
    }
    @discardableResult static func write(_ snapshot: ScreenshotSystemSnapshot) -> Bool {
        CFPreferencesSetAppValue("target" as CFString, snapshot.target as CFPropertyList?, domain)
        CFPreferencesSetAppValue("show-thumbnail" as CFString, snapshot.thumbnail as CFPropertyList?, domain)
        CFPreferencesSetAppValue("target-screenshot" as CFString, snapshot.screenshotTarget as CFPropertyList?, domain)
        guard CFPreferencesAppSynchronize(domain) else { return false }
        // SystemUIServer listens for this notification to refresh its capture preferences.
        DistributedNotificationCenter.default().postNotificationName(Notification.Name("com.apple.screencapture.prefschanged"), object: nil, userInfo: nil, deliverImmediately: true)
        let actual = read()
        return actual.target == snapshot.target && actual.thumbnail == snapshot.thumbnail && actual.screenshotTarget == snapshot.screenshotTarget
    }
    static func prepareFilePreviews() -> Bool {
        let previous = read()
        if write(.init(target: "file", thumbnail: true, screenshotTarget: "file")) { return true }
        _ = write(previous)
        return false
    }
}
