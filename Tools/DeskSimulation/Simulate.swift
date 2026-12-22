import Cocoa

private let a = "native-default", b = "00000000-0000-0000-0000-00000000000B"
private let c = "00000000-0000-0000-0000-00000000000C", d = "00000000-0000-0000-0000-00000000000D", e = "00000000-0000-0000-0000-00000000000E"

@main @MainActor enum Simulate {
    static let scenarios: [(String, (Run) async -> Void)] = [
        ("floating-desk", floatingDesk), ("tiled-desk", tiledDesk), ("interrupted", interrupted), ("stopped", stopped),
        ("strays-and-refusals", straysAndRefusals), ("relaunched", relaunched), ("undo-and-off", undoAndOff),
        ("staged-dock", stagedDock), ("woken", woken), ("late-return", lateReturn), ("late-return-tiled", lateReturnTiled)
    ]
    static func main() async {
        guard let name = CommandLine.arguments.dropFirst().first, name != "--list" else { print(scenarios.map(\.0).joined(separator: "\n")); return }
        guard let scenario = scenarios.first(where: { $0.0 == name }) else { exit(2) }
        let run = Run(name)
        await scenario.1(run)
        print(run.failures == 0 ? "✔ \(name)" : "✘ \(name): \(run.failures) failed")
        exit(run.failures == 0 ? 0 : 1)
    }

    /// Lid: one desktop. Wide: two. Tall: two. Ten windows, tiling off.
    static func floatingDesk(_ run: Run) async {
        let world = World.shared
        await run.settle(3)
        let docked = run.positions
        run.check(run.controller.currentDesk?.windowCount == 5, "visible desktops are recorded")
        world.show(c); await run.settle(3); world.show(e); await run.settle(3)
        run.check(run.controller.currentDesk?.windowCount == 10, "each desktop is recorded as it shows")
        let id = run.controller.currentDeskID
        world.undock(); await run.settle(13)
        run.check(run.controller.currentDeskTitle == "Laptop only", "undocked is its own desk")
        run.check(run.controller.deskStore[id]?.windowCount == 10, "undocking leaves the docked desk alone")
        world.drag(1, to: CGRect(x: 300, y: 300, width: 500, height: 400)); run.controller.refreshChoices(); await run.settle(3)
        world.dock(); await run.settle(3)
        run.check(run.moved(from: docked, only: [1, 6, 7, 8, 9, 10]) == [], "visible windows go back within a few seconds")
        run.check(run.controller.deskProgress?.otherDesktops == 2, "the panel counts the desktops still to come")
        run.check(run.controller.deskStore[id]?.windowCount == 10, "nothing is forgotten meanwhile")
        world.show(b); await run.settle(3); world.show(d); await run.settle(3)
        run.check(run.moved(from: docked) == [], "the others go back when they show")
        await run.settle(8)
        run.check(run.controller.deskProgress == nil && run.controller.deskRestore == nil, "the restore ends")
        run.check(run.controller.currentDesk?.lastRestored?.placed == 10, "ten of ten are reported")
        let count = world.placements
        await run.settle(4)
        run.check(world.placements == count, "nothing keeps moving afterwards")
    }

    static func tiledDesk(_ run: Run) async {
        let world = World.shared
        run.controller.preferences.screens = ["wide": TilingScreenSettings(layout: .side, capacity: 3, gap: 8, mainShare: 0.6), "tall": TilingScreenSettings(layout: .rows, capacity: 3, gap: 8)]
        run.controller.setEnabled(true); await run.settle(3)
        // Put the third window in the main tile, so the order is a choice.
        run.controller.promote(reference: .init(id: 4, pid: 4)); await run.settle(4)
        let docked = run.positions
        world.undock(); await run.settle(3)
        run.check(run.moved(from: docked) != [], "the lid tiles what it shows")
        world.dock(strays: [2]); await run.settle(5)
        run.check(run.moved(from: docked, only: [1, 2, 3, 4, 5]) == [], "every tile holds the same window, even one macOS left behind")
        await run.settle(8)
        run.check(run.controller.currentDesk?.windowCount == 5 && run.controller.currentDesk?.displays[1].desktops.contains { $0.tiled } == true, "the tiled desk is recorded again")
    }

    /// A click stops a pass. The restore carries on once the button is up.
    static func interrupted(_ run: Run) async {
        let world = World.shared
        await run.settle(3)
        let docked = run.positions
        world.undock(); await run.settle(3)
        var clicks = 0
        world.beforePlacing = { if clicks < 2 { clicks += 1; run.controller.cancelInFlight() } }
        world.dock(); await run.settle(9)
        run.check(clicks == 2 && run.moved(from: docked, only: [1, 2, 3, 4, 5]) == [], "two interruptions do not end it")
    }

    static func stopped(_ run: Run) async {
        let world = World.shared
        await run.settle(3)
        world.undock(); await run.settle(3)
        let id = TilingDesk.id(["lid", "wide", "tall"])
        run.controller.updateDesk(id) { $0.restores = false }
        world.dock(); let left = run.positions; await run.settle(3)
        run.check(run.moved(from: left) == [] && run.controller.deskRestore == nil, "the switch is respected")
        world.undock(); await run.settle(3)
        run.controller.updateDesk(id) { $0.restores = true }
        world.dock(); await run.settle(0.9); run.controller.stopDeskRestore()
        let stopped = run.positions; await run.settle(4)
        run.check(run.moved(from: stopped) == [] && run.controller.deskProgress == nil, "stop leaves windows as they are")
    }

    static func straysAndRefusals(_ run: Run) async {
        let world = World.shared
        await run.settle(3)
        let docked = run.positions
        world.undock(); await run.settle(3)
        world.close(3)
        world.windows[world.windows.firstIndex { $0.reference.id == 4 }!].refuses = true
        let index = world.windows.firstIndex { $0.reference.id == 5 }!
        world.windows[index].minimum = CGSize(width: 1400, height: 900)
        world.dock(strays: [2]); await run.settle(4)
        run.check(run.moved(from: docked, only: [1, 2]) == [], "one app that refuses does not hold up the others")
        run.check(World.tall.frame.contains(world[5].frame) && world[5].frame.width == 1400, "an app that needs more room still reaches its display")
        await run.settle(8)
        let result = run.controller.currentDesk?.lastRestored
        run.check(result?.placed == 3 && result?.total == 5, "a closed and a refusing window are not counted as back, got \(String(describing: result))")
        run.check(world.placements < 12, "a window that settled elsewhere is not moved again and again (\(world.placements))")
    }

    /// DeskWisp restarted, and so did every app, while away from the desk.
    static func relaunched(_ run: Run) async {
        let world = World.shared
        await run.settle(3)
        let docked = run.positions
        world.undock(); await run.settle(3)
        run.controller.setToolsActive(false)
        run.forgetIdentities()
        for index in world.windows.indices { let old = world.windows[index]; world.windows[index] = .init(reference: .init(id: old.reference.id + 100, pid: old.reference.pid + 100), path: old.path, frame: old.frame, desktop: old.desktop) }
        run.start(); await run.settle(2)
        world.dock(); await run.settle(4)
        let now = Dictionary(uniqueKeysWithValues: run.positions.map { ($0.key - 100, $0.value) })
run.check(run.sameApps(now, docked), "each app's windows take its saved places")
    }

    static func undoAndOff(_ run: Run) async {
        let world = World.shared
        await run.settle(3)
        world.undock(); await run.settle(3)
        world.dock(); let before = run.positions; await run.settle(3)
        run.check(run.moved(from: before) != [], "the desk went back")
        run.controller.undo(); await run.settle(4)
        run.check(run.moved(from: before) == [], "Undo returns every window and the restore does not fight it: \(run.moved(from: before))")
        world.show(c); run.controller.setToolsActive(false)
        let paused = run.positions; world.show(b); await run.settle(3)
        run.check(run.moved(from: paused) == [] && run.controller.deskRestore == nil, "Pause ends it")
    }

    static func stagedDock(_ run: Run) async {
        let world = World.shared
        await run.settle(3)
        let docked = run.positions
        world.undock(); await run.settle(3)
        world.dock()
        // The tall display is slower to appear than the settling time.
        world.screens = [World.lid, World.wide]; world.screensChanged(); await run.settle(2)
        world.screens = [World.lid, World.wide, World.tall]; world.screensChanged(); await run.settle(4)
        run.check(run.moved(from: docked, only: [1, 2, 3, 4, 5]) == [], "displays that arrive one by one end in the full desk")
        await run.settle(10)
        run.check(!run.controller.deskStore.desks.contains { $0.displays.count == 2 }, "a passing combination is not remembered")
    }

    static func woken(_ run: Run) async {
        let world = World.shared
        await run.settle(3)
        let docked = run.positions
        let centre = NSWorkspace.shared.notificationCenter
        centre.post(name: NSWorkspace.willSleepNotification, object: nil)
        for id: UInt32 in [2, 3, 5] { world.drag(id, to: CGRect(x: 10, y: 10, width: 700, height: 600)) }
        run.controller.refreshChoices(); await run.settle(2)
        centre.post(name: NSWorkspace.didWakeNotification, object: nil); await run.settle(4)
        run.check(run.moved(from: docked) == [], "windows shuffled during sleep go back")
        run.check(run.controller.deskProgress == nil && run.controller.currentDesk?.lastRestored == nil, "without announcing it")
    }

    static func lateReturn(_ run: Run) async { await late(run) }
    static func lateReturnTiled(_ run: Run) async { run.controller.setEnabled(true); await run.settle(3); await late(run) }
    private static func late(_ run: Run) async {
        let world = World.shared
        await run.settle(4)
        let docked = run.positions
        world.undock(); await run.settle(3)
        world.dock(); await run.settle(3)
        world.drag(4, to: CGRect(x: 20, y: 20, width: 800, height: 600)); await run.settle(4)
        run.check(run.moved(from: docked, only: [1, 2, 3, 4, 5]) == [], "a window macOS moves again soon after goes back again")
    }
}

@MainActor final class Run {
    let name: String
    var failures = 0
    var controller: TilingController!
    private let defaults = MemoryDefaults()

    init(_ name: String) {
        self.name = name
        let world = World.shared
        world.screens = [World.lid, World.wide, World.tall]
        world.desktops = ["lid": [a], "wide": [b, c], "tall": [d, e]]
        world.showing = ["lid": a, "wide": b, "tall": d]
        func wide(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect { CGRect(x: 1512 + x, y: y, width: w, height: h) }
        func tall(_ y: CGFloat, _ h: CGFloat) -> CGRect { CGRect(x: 4072 + 20, y: y, width: 1400, height: h) }
        world.open(1, "Notes", on: a, CGRect(x: 100, y: 80, width: 900, height: 700))
        world.open(2, "Browser", on: b, wide(10, 10, 1500, 1300))
        world.open(3, "Browser", on: b, wide(1600, 700, 900, 650))
        world.open(4, "Terminal", on: b, wide(1600, 20, 900, 600))
        world.open(5, "Chat", on: d, tall(1300, 800))
        world.open(6, "Browser", on: c, wide(300, 200, 1200, 900))
        world.open(7, "Editor", on: c, wide(1700, 100, 800, 1200))
        world.open(8, "Mail", on: e, tall(20, 700))
        world.open(9, "Calendar", on: e, tall(800, 700))
        world.open(10, "Notes", on: e, tall(1600, 800))
        start()
    }
    func start() {
        controller = TilingController(arranger: WindowArranger(), defaults: defaults)
        controller.preferences.keyboardEnabled = false
        controller.setToolsActive(true)
    }
    func forgetIdentities() {
        var store = TilingDeskStore.load(from: defaults, session: "simulation"); store.session = "an earlier login"; store.save(to: defaults)
    }
    func settle(_ seconds: Double) async { try? await Task.sleep(for: .seconds(seconds)) }
    func check(_ condition: Bool, _ what: String) { if !condition { failures += 1; print("  ✘ \(name): \(what)") } }
    var positions: [UInt32: CGRect] { Dictionary(uniqueKeysWithValues: World.shared.windows.map { ($0.reference.id, $0.frame) }) }
    func moved(from before: [UInt32: CGRect], only: Set<UInt32>? = nil) -> [UInt32] {
        let now = positions
        return before.keys.filter { only?.contains($0) ?? true }.filter { id in now[id].map { !WindowArranger.nearlyEqual($0, before[id]!) } ?? true }.sorted()
    }
    /// Windows of one app may trade places when nothing else tells them apart.
    func sameApps(_ now: [UInt32: CGRect], _ before: [UInt32: CGRect]) -> Bool {
        func key(_ frame: CGRect) -> String { [frame.minX, frame.minY, frame.width, frame.height].map { "\(Int($0.rounded()))" }.joined(separator: ",") }
        return [1, 4, 5].allSatisfy { now[$0].map(key) == before[$0].map(key) } && Set([2, 3].compactMap { now[$0].map(key) }) == Set([2, 3].compactMap { before[$0].map(key) })
    }
}
