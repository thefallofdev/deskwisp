import Foundation

// macOS switches an event tap off when one callback runs late. A single late
// callback is not a reason to stop every tool, but a tap that keeps timing out
// must be left off so ordinary input stays safe.
struct InputTapRecovery {
    static let limit = 5
    static let period: TimeInterval = 30
    private var interruptions: [TimeInterval] = []

    mutating func shouldResume(at now: TimeInterval) -> Bool {
        interruptions.removeAll { now - $0 > Self.period }
        interruptions.append(now)
        return interruptions.count <= Self.limit
    }
    mutating func reset() { interruptions.removeAll() }
}

// One unconfirmed switch can simply be a busy moment. Repeated ones rest the
// instant path briefly; callers use the ordinary macOS switch until it ends.
struct SpaceSwitchHealth {
    static let limit = 3
    static let rest: TimeInterval = 30
    private var misses = 0
    private var restingUntil: TimeInterval?

    func allows(at now: TimeInterval) -> Bool { restingUntil.map { now >= $0 } ?? true }
    mutating func confirmed() { misses = 0; restingUntil = nil }
    /// Returns true when the instant path starts resting.
    mutating func missed(at now: TimeInterval) -> Bool {
        misses += 1
        guard misses >= Self.limit else { return false }
        restingUntil = now + Self.rest
        return true
    }
    mutating func reset() { misses = 0; restingUntil = nil }
}

// Back and Forward are sent as ⌘[ and ⌘]. Those keys mean something else in
// editors and terminals, so only apps that use them for history receive them.
enum NavigationKeys {
    private static let apps: Set<String> = [
        "com.apple.finder", "com.apple.systempreferences", "com.apple.AppStore",
        "com.apple.Safari", "com.apple.SafariTechnologyPreview",
        "com.google.Chrome", "com.google.Chrome.beta", "com.google.Chrome.dev", "com.google.Chrome.canary",
        "org.chromium.Chromium", "net.imput.helium", "com.brave.Browser", "com.brave.Browser.beta", "com.brave.Browser.nightly",
        "com.microsoft.edgemac", "com.microsoft.edgemac.Beta", "com.microsoft.edgemac.Dev", "com.microsoft.edgemac.Canary",
        "company.thebrowser.Browser", "company.thebrowser.dia", "com.vivaldi.Vivaldi", "com.operasoftware.Opera",
        "org.mozilla.firefox", "org.mozilla.firefoxdeveloperedition", "org.mozilla.nightly", "app.zen-browser.zen",
        "com.kagi.kagimacOS", "com.duckduckgo.macos.browser",
        "com.tinyspeck.slackmacgap", "notion.id"
    ]
    // Websites installed as apps keep their browser's history keys.
    private static let webAppPrefixes = ["com.apple.Safari.WebApp.", "com.google.Chrome.app.", "com.microsoft.edgemac.app.", "com.brave.Browser.app."]

    static func supported(by bundleIdentifier: String?) -> Bool {
        guard let bundleIdentifier else { return false }
        return apps.contains(bundleIdentifier) || webAppPrefixes.contains { bundleIdentifier.hasPrefix($0) }
    }
}
