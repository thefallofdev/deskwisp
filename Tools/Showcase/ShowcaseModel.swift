import Cocoa
import Observation

// This fixture replaces AppModel only in the standalone showcase build. It never
// reads preferences, starts input handling, scans windows, or requests access.
@MainActor @Observable final class AppModel {
    var preferences = Preferences()
    var active = true
    var trusted = true
    var conflicts: [String] = []
    var message = "Your tools are active"
    var spacesResting = false
    var startsAtLogin = true
    var loginNeedsApproval = false
    var loginNote = "Quiet in the menu bar, with your tools on."
    var settingsMessage = ""
    var targetDisplay = "demo-external"
    var displays = [
        DisplayChoice(id: "demo-built-in", number: 1, name: "Built-in Retina Display",
                      frame: CGRect(x: 0, y: 0, width: 1512, height: 982),
                      visibleFrame: CGRect(x: 0, y: 25, width: 1512, height: 957)),
        DisplayChoice(id: "demo-external", number: 2, name: "External Display",
                      frame: CGRect(x: 1512, y: 0, width: 2560, height: 1440),
                      visibleFrame: CGRect(x: 1512, y: 25, width: 2560, height: 1415))
    ]
    let tiling = TilingController(arranger: WindowArranger(), monitoring: false)

    init() {
        tiling.preferences.enabled = true
        tiling.running = true
        tiling.status = "Automatic tiling is on. Each display keeps its own layout."
        tiling.activeAppName = "Terminal"
        tiling.activeAppPath = "/System/Applications/Utilities/Terminal.app"
        tiling.windowChoices = [
            TiledWindowChoice(id: WindowReference(id: 1, pid: 1), name: "Terminal", path: "/System/Applications/Utilities/Terminal.app", displayID: "demo-external", tile: 0, stackCount: 1, isFloating: false),
            TiledWindowChoice(id: WindowReference(id: 2, pid: 2), name: "Calendar", path: "/System/Applications/Calendar.app", displayID: "demo-external", tile: 1, stackCount: 1, isFloating: false),
            TiledWindowChoice(id: WindowReference(id: 5, pid: 5), name: "Safari", path: "/Applications/Safari.app", displayID: "demo-built-in", tile: 0, stackCount: 2, isFloating: false),
            TiledWindowChoice(id: WindowReference(id: 6, pid: 6), name: "Safari", path: "/Applications/Safari.app", displayID: "demo-built-in", tile: 0, stackCount: 2, isFloating: false),
            TiledWindowChoice(id: WindowReference(id: 7, pid: 7), name: "Music", path: "/System/Applications/Music.app", displayID: "demo-built-in", tile: 1, stackCount: 1, isFloating: false),
            TiledWindowChoice(id: WindowReference(id: 3, pid: 3), name: "Notes", path: "/System/Applications/Notes.app", displayID: "demo-external", tile: 2, stackCount: 1, isFloating: false)
        ]
        tiling.preferences.screens = ["demo-external": TilingScreenSettings(layout: .side, capacity: 3, gap: 8, mainShare: 0.6), "demo-built-in": TilingScreenSettings(layout: .columns, capacity: 2, gap: 8, mainShare: 0.5)]
        tiling.status = "Automatic tiling is on. Each display keeps its own layout."
        tiling.setups = [
            TilingSetup(name: "Daily desk", displays: [
                TilingSetupDisplay(id: "demo-external", name: "External Display", settings: TilingScreenSettings(), tiles: [["/System/Applications/Utilities/Terminal.app"], ["/System/Applications/Calendar.app"], ["/System/Applications/Notes.app"]])
            ])
        ]
    }

    func showDockedDesktops(capturing: Bool = false) {
        displays.append(DisplayChoice(id: "demo-portrait", number: 3, name: "Portrait Display",
                                      frame: CGRect(x: -1440, y: 0, width: 1440, height: 2560),
                                      visibleFrame: CGRect(x: -1440, y: 25, width: 1440, height: 2535)))
        tiling.running = false
        tiling.preferences.newWindows = .float
        tiling.running = true
        tiling.windowChoices.append(TiledWindowChoice(id: WindowReference(id: 4, pid: 4), name: "Google Chrome", path: "/Applications/Google Chrome.app", displayID: targetDisplay, tile: nil, stackCount: 0, isFloating: true))
        let chrome = "/Applications/Google Chrome.app"
        let calendar = "/System/Applications/Calendar.app"
        let notes = "/System/Applications/Notes.app"
        let terminal = "/System/Applications/Utilities/Terminal.app"
        let royal = "/Applications/Royal TSX.app"
        let desktopTiles: [[[[String]]]] = [
            [[[chrome]], [[calendar], [notes]]],
            [[[terminal], [calendar], [notes]], [[chrome], [chrome]]],
            [[[royal], [terminal]], []]
        ]
        let saved: [TilingSetupDisplay] = displays.enumerated().map { displayIndex, display in
            TilingSetupDisplay(id: display.id, name: display.name, settings: TilingScreenSettings(), tiles: [], desktops:
                desktopTiles[displayIndex].enumerated().map { desktopIndex, tiles in
                    TilingSetupDesktop(id: "00000000-0000-0000-0000-\(String(format: "%012d", displayIndex * 2 + desktopIndex + 1))",
                                       ordinal: desktopIndex + 1, settings: TilingScreenSettings(), tiles: tiles, verifiedVisibleCapture: true)
                })
        }
        tiling.setups = [TilingSetup(name: "Default-Docked", displays: saved)]
        tiling.capturingSetup = capturing
        tiling.setupCaptureProgress = capturing ? [
            "3 of 6 desktops captured",
            "Built-in Retina Display: Desktop 1 captured · Desktop 2 remaining",
            "External Display: Desktop 1 captured · Desktop 2 remaining",
            "Portrait Display: Desktop 1 captured · Desktop 2 remaining"
        ] : []
        tiling.status = capturing ? "Visit each remaining desktop to finish capturing this setup." : "Default-Docked saves 6 verified desktops on 3 displays. New windows stay floating."
    }

    // Actions are inert: the exporter renders the shipping views, not a running
    // controller. These signatures also catch drift in the view's dependencies.
    func toggleActive() {}
    func openPrivacy() {}
    func setStartsAtLogin(_ enabled: Bool) {}
    func openLoginItems() {}
    func exportSettings() {}
    func importSettings() {}
}
