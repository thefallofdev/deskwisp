import Cocoa
import Observation

// This fixture replaces AppModel only in the standalone showcase build. It never
// reads preferences, starts input handling, scans windows, or requests access.
@MainActor @Observable final class AppModel {
    var preferences = Preferences()
    var screenshotPreferences = ScreenshotPreferences(enabled: true)
    var screenshotMessage = "Region captures go straight to paste. Full-screen captures keep the macOS editor."
    var screenshotFilePreviewsReady = true
    var canRestoreScreenshotSettings = true
    var layouts = [LayoutPreset()]
    var selectedLayout = 0
    var active = true
    var trusted = true
    var conflicts: [String] = []
    var message = "Your tools are active"
    var lastAction = "Your shortcuts are ready."
    var layoutMessage = "Move your assigned windows to their saved positions on the chosen display."
    var layoutMode: LayoutPageMode = .singleWindow
    var canUndoLayout = false
    var singleWindowChoices: [SingleWindowChoice] = [SingleWindowChoice(id: WindowReference(id: 1, pid: 1), name: "Safari")]
    var selectedWindow: WindowReference? = WindowReference(id: 1, pid: 1)
    var singleWindowGap = 20.0
    var applications: [AppChoice] = []
    var targetDisplay = "demo-external"
    var displays = [
        DisplayChoice(id: "demo-built-in", number: 1, name: "Built-in Retina Display",
                      frame: CGRect(x: 0, y: 0, width: 1512, height: 982),
                      visibleFrame: CGRect(x: 0, y: 25, width: 1512, height: 957)),
        DisplayChoice(id: "demo-external", number: 2, name: "External Display",
                      frame: CGRect(x: 1512, y: 0, width: 2560, height: 1440),
                      visibleFrame: CGRect(x: 1512, y: 25, width: 2560, height: 1415))
    ]
    var targetName: String { "Display 2 · External Display" }
    let input = ShowcaseInput()

    // Actions are inert: the exporter renders the shipping views, not a running
    // controller. These signatures also catch drift in the view's dependencies.
    func toggleActive() {}
    func openPrivacy() {}
    func identifyDisplays() {}
    func detectLayout() {}
    func newLayout() {}
    func resizeSlots(_ count: Int) {}
    func chooseApp(slot: Int) {}
    func clearSlot(_ slot: Int) {}
    func assign(url: URL, slot: Int) {}
    func selectLayout() {}
    func openLayoutApps() {}
    func applyLayout() {}
    func refreshSingleWindows() {}
    func applySingleWindowGap() {}
    func setRestoreOnReconnect(_ enabled: Bool) {}
    func undoLayout() {}
    func setScreenshotControls(_ enabled: Bool) {}
    func editScreenshotBinding(_ binding: ScreenshotBinding) {}
    func recommendedScreenshots() {}
    func restoreScreenshotSettings() {}
    func useMacScreenshotDefaults() {}
}

struct ShowcaseInput {
    func perform(_ action: MouseAction) -> Bool { false }
}
