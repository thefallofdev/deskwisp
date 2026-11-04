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
    var layoutMode: LayoutPageMode = .tiling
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
    let tiling = TilingController(arranger: WindowArranger(), monitoring: false)

    init() {
        tiling.preferences.enabled = true
        tiling.running = true
        tiling.status = "Automatic tiling is on. New windows find their place on each display."
        tiling.activeAppName = "Terminal"
        tiling.activeAppPath = "/System/Applications/Utilities/Terminal.app"
        tiling.windowChoices = [
            TiledWindowChoice(id: WindowReference(id: 1, pid: 1), name: "Terminal", path: "/System/Applications/Utilities/Terminal.app", displayID: "demo-external", tile: 0, stackCount: 1, isFloating: false),
            TiledWindowChoice(id: WindowReference(id: 2, pid: 2), name: "Calendar", path: "/System/Applications/Calendar.app", displayID: "demo-external", tile: 1, stackCount: 1, isFloating: false),
            TiledWindowChoice(id: WindowReference(id: 3, pid: 3), name: "Notes", path: "/System/Applications/Notes.app", displayID: "demo-external", tile: 2, stackCount: 1, isFloating: false)
        ]
        tiling.setups = [
            TilingSetup(name: "Daily desk", displays: [
                TilingSetupDisplay(id: "demo-external", name: "External Display", settings: TilingScreenSettings(), tiles: [["/System/Applications/Utilities/Terminal.app"], ["/System/Applications/Calendar.app"], ["/System/Applications/Notes.app"]])
            ])
        ]
    }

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
