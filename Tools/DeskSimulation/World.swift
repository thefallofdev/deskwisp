import Cocoa

// Stand-ins the copied sources find before the ones in AppKit.
func AXIsProcessTrusted() -> Bool { true }
final class NSScreen: Equatable {
    let localizedName: String, frame: CGRect, visibleFrame: CGRect
    init(_ name: String, _ frame: CGRect) { localizedName = name; self.frame = frame; visibleFrame = CGRect(x: frame.minX, y: frame.minY, width: frame.width, height: frame.height - 25) }
    static func == (first: NSScreen, second: NSScreen) -> Bool { first === second }
    @MainActor static var screens: [NSScreen] { World.shared.screens }
    @MainActor static var main: NSScreen? { screens.first }
}

/// Behaves like macOS where it matters here: only windows on visible desktops
/// can be read or moved, and a missing display hands its desktops to the lid.
@MainActor final class World {
    static let shared = World()
    struct Window { let reference: WindowReference; let path: String; var frame: CGRect; var desktop: String; var minimum = CGSize(width: 100, height: 80); var refuses = false }
    static let lid = NSScreen("lid", CGRect(x: 0, y: 0, width: 1512, height: 982))
    static let wide = NSScreen("wide", CGRect(x: 1512, y: 0, width: 2560, height: 1440))
    static let tall = NSScreen("tall", CGRect(x: 4072, y: 0, width: 1440, height: 2560))

    var screens = [lid]
    var desktops: [String: [String]] = ["lid": []] // display → desktops, in order
    var showing: [String: String] = [:]
    var windows: [Window] = []
    var placements = 0
    var beforePlacing: (() -> Void)?

    func catalog() -> TilingDesktopCatalog? {
        let ids = desktops.values.flatMap { $0 }.sorted()
        return TilingDesktopCatalog(displays: DisplayChoice.current(), desktops: screens.flatMap { screen in
            (desktops[screen.localizedName] ?? []).enumerated().map { index, id in
                .init(id: id, runtimeID: UInt64(ids.firstIndex(of: id)! + 1), displayID: screen.localizedName, ordinal: index + 1, isCurrent: showing[screen.localizedName] == id,
                      orientation: screen.frame.height > screen.frame.width ? "portrait" : "landscape")
            }
        })
    }
    private var visible: [Window] { windows.filter { showing.values.contains($0.desktop) } }
    private func arrangerWindow(_ window: Window) -> WindowArranger.Window {
        .init(element: AXUIElementCreateApplication(window.reference.pid), id: window.reference.id, pid: window.reference.pid, path: window.path, frame: window.frame)
    }
    func scan() async -> [WindowArranger.Window] {
        try? await Task.sleep(for: .milliseconds(20))
        return visible.map(arrangerWindow)
    }
    func snapshot() async -> TilingWorkspaceSnapshot? {
        let before = catalog()
        let scanned = await scan()
        guard let catalog = catalog(), catalog == before else { return nil }
        let places = Dictionary(uniqueKeysWithValues: visible.map { window in (window.reference, catalog.desktops.filter { $0.id == window.desktop }.map(\.location)) })
        return .init(catalog: catalog, windows: scanned, locationsByWindow: places, hiddenAppPaths: [])
    }
    func place(_ placements: [WindowArranger.Placement], arranger: WindowArranger, captureUndo: Bool, token: TilingCancellationToken) async -> WindowArranger.PlacementResult {
        beforePlacing?()
        try? await Task.sleep(for: .milliseconds(40))
        guard !token.isCancelled else { return .init(succeeded: false, message: "Cancelled") }
        guard placements.allSatisfy({ item in visible.contains { $0.reference == item.window.reference } }) else { return .init(succeeded: false, message: "The visible windows changed.", retryable: true) }
        let refused = placements.filter { item in
            let window = windows.first { $0.reference == item.window.reference }!
            guard !window.refuses else { return true }
            guard item.frame.width + 4 < window.minimum.width || item.frame.height + 4 < window.minimum.height else { return false }
            arranger.learnedMinimums[window.path] = window.minimum
            return true
        }.map(\.window.reference)
        guard refused.isEmpty else { return .init(succeeded: false, refused: refused, message: "Refused") }
        var originals: [WindowReference: WindowArranger.Original] = [:]
        for item in placements {
            let index = windows.firstIndex { $0.reference == item.window.reference }!
            if !WindowArranger.nearlyEqual(windows[index].frame, item.frame) {
                originals[item.window.reference] = .init(window: item.window.element, reference: item.window.reference, frame: arranger.flip(windows[index].frame))
                self.placements += 1
            }
            move(index, to: item.frame)
        }
        if captureUndo { arranger.tilingHistory.record(originals, baseline: arranger.undoBaseline, at: ProcessInfo.processInfo.systemUptime) }
        return .init(succeeded: true, message: "Placed", placedFrames: Dictionary(uniqueKeysWithValues: placements.map { ($0.window.reference, $0.frame) }))
    }
    func undo(_ step: TilingUndoHistory<WindowArranger.Original>.Step, arranger: WindowArranger) async -> Bool {
        for (reference, original) in step.items { if let index = windows.firstIndex(where: { $0.reference == reference }) { move(index, to: arranger.flip(original.frame)) } }
        return true
    }
    private func move(_ index: Int, to frame: CGRect) {
        windows[index].frame = frame
        let screen = screens.first { LayoutDetection.belongs(frame, to: $0.frame, allScreens: screens.map(\.frame)) }
        if let screen, let desktop = showing[screen.localizedName] { windows[index].desktop = desktop }
    }

    // MARK: What a person or macOS does

    func open(_ id: UInt32, _ app: String, on desktop: String, _ frame: CGRect) {
        windows.append(.init(reference: .init(id: id, pid: Int32(id)), path: "/Applications/\(app).app", frame: frame, desktop: desktop))
    }
    func drag(_ id: UInt32, to frame: CGRect) { move(windows.firstIndex { $0.reference.id == id }!, to: frame) }
    func close(_ id: UInt32) { windows.removeAll { $0.reference.id == id } }
    subscript(id: UInt32) -> Window { windows.first { $0.reference.id == id }! }
    func show(_ desktop: String) {
        let display = desktops.first { $0.value.contains(desktop) }!.key
        showing[display] = desktop
        NSWorkspace.shared.notificationCenter.post(name: NSWorkspace.activeSpaceDidChangeNotification, object: nil)
    }
    func screensChanged() { NotificationCenter.default.post(name: NSApplication.didChangeScreenParametersNotification, object: nil) }

    private var away: [String: ([String], String)] = [:]
    /// The other displays go. Their desktops queue up behind the lid's own.
    func undock() {
        for screen in screens where screen !== Self.lid {
            away[screen.localizedName] = (desktops[screen.localizedName]!, showing[screen.localizedName]!)
            desktops["lid"]! += desktops.removeValue(forKey: screen.localizedName)!
            showing[screen.localizedName] = nil
        }
        screens = [Self.lid]
        for index in windows.indices where !Self.lid.frame.contains(windows[index].frame) {
            let size = windows[index].frame.size
            windows[index].frame = CGRect(x: 40, y: 40, width: min(size.width, 1300), height: min(size.height, 850))
        }
        screensChanged()
    }
    /// The displays return with their desktops, but the windows keep the size and
    /// corner they had on the lid. `strays` stay behind on the lid's desktop.
    func dock(strays: Set<UInt32> = []) {
        screens = [Self.lid, Self.wide, Self.tall]
        for (display, (ids, current)) in away {
            desktops["lid"]!.removeAll { ids.contains($0) }
            desktops[display] = ids; showing[display] = current
            let origin = screens.first { $0.localizedName == display }!.frame.origin
            for index in windows.indices where ids.contains(windows[index].desktop) {
                if strays.contains(windows[index].reference.id) { windows[index].desktop = showing["lid"]! }
                else { windows[index].frame.origin = CGPoint(x: origin.x + 60, y: origin.y + 60) }
            }
        }
        away = [:]
        screensChanged()
    }
}

final class MemoryDefaults: UserDefaults {
    private var values: [String: Any] = [:]
    override func object(forKey key: String) -> Any? { values[key] }
    override func data(forKey key: String) -> Data? { values[key] as? Data }
    override func dictionary(forKey key: String) -> [String: Any]? { values[key] as? [String: Any] }
    override func set(_ value: Any?, forKey key: String) { values[key] = value }
}
