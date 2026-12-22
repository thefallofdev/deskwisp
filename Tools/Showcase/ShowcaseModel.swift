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
            TiledWindowChoice(id: WindowReference(id: 5, pid: 5), name: "Safari", path: "/System/Cryptexes/App/System/Applications/Safari.app", displayID: "demo-built-in", tile: 0, stackCount: 2, isFloating: false),
            TiledWindowChoice(id: WindowReference(id: 6, pid: 6), name: "Safari", path: "/System/Cryptexes/App/System/Applications/Safari.app", displayID: "demo-built-in", tile: 0, stackCount: 2, isFloating: false),
            TiledWindowChoice(id: WindowReference(id: 7, pid: 7), name: "Music", path: "/System/Applications/Music.app", displayID: "demo-built-in", tile: 1, stackCount: 1, isFloating: false),
            TiledWindowChoice(id: WindowReference(id: 3, pid: 3), name: "Notes", path: "/System/Applications/Notes.app", displayID: "demo-external", tile: 2, stackCount: 1, isFloating: false)
        ]
        tiling.preferences.screens = ["demo-external": TilingScreenSettings(layout: .side, capacity: 3, gap: 8, mainShare: 0.6), "demo-built-in": TilingScreenSettings(layout: .columns, capacity: 2, gap: 8, mainShare: 0.5)]
        tiling.status = "Automatic tiling is on. Each display keeps its own layout."
        tiling.deskDisplays = [desk("demo-built-in", "Built-in Retina Display", builtIn: true, aspect: 1.58), desk("demo-external", "External Display", aspect: 1.81)]
        remember(at: Calendar.current.date(bySettingHour: 8, minute: 41, second: 0, of: Date())!)
    }

    private func desk(_ id: String, _ name: String, builtIn: Bool = false, aspect: Double) -> TilingDeskDisplay {
        TilingDeskDisplay(id: id, name: name, builtIn: builtIn, aspect: aspect)
    }
    /// Two desktops per display, laid out by the shipping tiling geometry.
    private func remember(at date: Date) {
        let apps = ["Safari", "Notes", "Calendar", "Mail", "Messages", "Music", "Reminders", "Maps"].map { $0 == "Safari" ? "/System/Cryptexes/App/System/Applications/Safari.app" : "/System/Applications/\($0).app" }
        let layouts: [(TilingLayout, Int)] = [(.columns, 2), (.grid, 1), (.side, 3), (.columns, 2), (.rows, 3), (.grid, 1)]
        var next = 0
        var displays = tiling.deskDisplays
        for index in displays.indices {
            let area = CGRect(x: 0, y: 0, width: 1000 * displays[index].aspect, height: 1000)
            displays[index].desktops = (0..<2).map { desktop in
                let (layout, count) = layouts[index * 2 + desktop]
                let frames = TilingGeometry.frames(in: area, settings: TilingScreenSettings(layout: layout, capacity: count, gap: 0, mainShare: layout == .side ? 0.6 : 0.5), count: count)
                return TilingDeskDesktop(id: desktop == 0 ? TilingDesktopIdentity.nativeDefault : UUID().uuidString, ordinal: desktop + 1, tiled: true, windows: frames.enumerated().compactMap { tile, frame in
                    next += 1
                    return TilingDeskFrame(frame, in: area).map { TilingDeskWindow(path: apps[(next - 1) % apps.count], frame: $0, tile: tile) }
                })
            }
        }
        var here = TilingDesk(displays: displays)
        here.lastRestored = TilingDeskRestored(date: date, placed: here.windowCount, total: here.windowCount)
        let laptop = TilingDesk(displays: [displays.first { $0.builtIn }!])
        tiling.deskStore.desks = [here, laptop]
    }

    func showDockedDesktops() {
        displays.append(DisplayChoice(id: "demo-portrait", number: 3, name: "Portrait Display",
                                      frame: CGRect(x: -1440, y: 0, width: 1440, height: 2560),
                                      visibleFrame: CGRect(x: -1440, y: 25, width: 1440, height: 2535)))
        tiling.preferences.newWindows = .float
        tiling.running = true
        tiling.windowChoices.append(TiledWindowChoice(id: WindowReference(id: 4, pid: 4), name: "Google Chrome", path: "/Applications/Google Chrome.app", displayID: targetDisplay, tile: nil, stackCount: 0, isFloating: true))
        tiling.deskDisplays.append(desk("demo-portrait", "Portrait Display", aspect: 0.57))
        remember(at: Calendar.current.date(bySettingHour: 8, minute: 41, second: 0, of: Date())!)
    }
    func showRestore(placing: Bool) {
        showDockedDesktops()
        tiling.deskProgress = TilingDeskProgress(rows: [
            .init(id: "demo-external", name: "External Display", builtIn: false, state: .done(placed: 3, total: 3)),
            .init(id: "demo-portrait", name: "Portrait Display", builtIn: false, state: placing ? .restoring : .done(placed: 3, total: 3)),
            .init(id: "demo-built-in", name: "Built-in Retina Display", builtIn: true, state: placing ? .next : .done(placed: 2, total: 2))
        ], otherDesktops: 3)
    }
    func forgetEverything() { tiling.deskStore.desks = [] }

    // Actions are inert: the exporter renders the shipping views, not a running
    // controller. These signatures also catch drift in the view's dependencies.
    func toggleActive() {}
    func openPrivacy() {}
    func setStartsAtLogin(_ enabled: Bool) {}
    func openLoginItems() {}
    func exportSettings() {}
    func importSettings() {}
}
