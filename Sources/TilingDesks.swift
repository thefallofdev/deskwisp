import Foundation

// A desk is where every window sits for one set of connected displays. It is
// kept up to date while you work and used when those displays connect again.
// Only app paths, positions and tile order are saved: no titles or contents.

/// A frame as a share of the display's usable area, so it survives a change of
/// resolution. Windows may hang over an edge, unlike a tile.
struct TilingDeskFrame: Codable, Equatable {
    var x: Double
    var y: Double
    var width: Double
    var height: Double

    var isValid: Bool {
        [x, y, width, height].allSatisfy(\.isFinite) && abs(x) <= 4 && abs(y) <= 4 &&
            width > 0 && height > 0 && width <= 4 && height <= 4
    }
    init?(_ frame: CGRect, in area: CGRect) {
        guard area.width > 0, area.height > 0 else { return nil }
        x = Double((frame.minX - area.minX) / area.width)
        y = Double((frame.minY - area.minY) / area.height)
        width = Double(frame.width / area.width)
        height = Double(frame.height / area.height)
        guard isValid else { return nil }
    }
    init(_ saved: TilingSetupFrame) { x = saved.x; y = saved.y; width = saved.width; height = saved.height }
    func frame(in area: CGRect) -> CGRect {
        CGRect(x: area.minX + area.width * x, y: area.minY + area.height * y, width: area.width * width, height: area.height * height)
    }
    /// The same place with room for the app's smallest size, kept inside `area`.
    static func contained(_ frame: CGRect, minimum: CGSize, in area: CGRect) -> CGRect? {
        let size = CGSize(width: max(frame.width, minimum.width), height: max(frame.height, minimum.height))
        guard size.width <= area.width, size.height <= area.height else { return nil }
        return CGRect(x: min(max(frame.minX, area.minX), area.maxX - size.width), y: min(max(frame.minY, area.minY), area.maxY - size.height),
                      width: size.width, height: size.height)
    }
}

struct TilingDeskWindow: Codable, Equatable {
    var path: String
    var frame: TilingDeskFrame
    /// nil for a window that was floating, or when tiling was off.
    var tile: Int?
    /// Good for this login session only. The store clears it after a restart.
    var windowID: UInt32?
    var processID: Int32?

    var reference: WindowReference? {
        guard let windowID, let processID else { return nil }
        return WindowReference(id: windowID, pid: processID)
    }
    init(path: String, frame: TilingDeskFrame, tile: Int? = nil, reference: WindowReference? = nil) {
        self.path = path; self.frame = frame; self.tile = tile
        windowID = reference?.id; processID = reference?.pid
    }
}

struct TilingDeskDesktop: Codable, Equatable, Identifiable {
    var id: String // Space UUID or the explicit native-default identity.
    var ordinal: Int
    /// Whether automatic tiling held these windows, so floating means floating.
    var tiled = false
    /// macOS only lists windows on visible desktops, so an unvisited one is unknown.
    var visited = true
    /// In tile order, front of each stack first, then floating windows.
    var windows: [TilingDeskWindow] = []
}

struct TilingDeskDisplay: Codable, Equatable, Identifiable {
    var id: String
    var name: String
    var builtIn: Bool
    var aspect: Double
    var desktops: [TilingDeskDesktop] = []
}

struct TilingDeskRestored: Codable, Equatable {
    var date: Date
    var placed: Int
    var total: Int
}

struct TilingDesk: Codable, Equatable, Identifiable {
    var displays: [TilingDeskDisplay]
    var restores = true
    var opensApps = false
    var updated = Date()
    var lastRestored: TilingDeskRestored?

    var id: String { Self.id(displays.map(\.id)) }
    static func id(_ displays: [String]) -> String { displays.sorted().joined(separator: "+") }

    var desktopCount: Int { displays.reduce(0) { $0 + $1.desktops.count } }
    var windowCount: Int { displays.reduce(0) { $0 + $1.desktops.reduce(0) { $0 + $1.windows.count } } }
    var laptopOnly: Bool { displays.count == 1 && displays[0].builtIn }
    var summary: String {
        "\(displays.count) \(displays.count == 1 ? "display" : "displays") · \(desktopCount) \(desktopCount == 1 ? "desktop" : "desktops")"
    }
    func desktop(at location: TilingDesktopLocation) -> TilingDeskDesktop? {
        displays.first { $0.id == location.displayID }?.desktops.first { $0.id == location.desktopID }
    }
    var locations: [TilingDesktopLocation] {
        displays.flatMap { display in display.desktops.map { .init(displayID: display.id, desktopID: $0.id) } }
    }

    /// "Docked" is enough until there are two docks to tell apart.
    static func title(of displays: [TilingDeskDisplay], among desks: [TilingDesk]) -> String {
        if displays.count == 1 && displays[0].builtIn { return "Laptop only" }
        let external = displays.filter { !$0.builtIn }.map(\.name)
        let docked = Set(desks.filter { !$0.laptopOnly }.map(\.id)).union([id(displays.map(\.id))])
        guard docked.count > 1 || !displays.contains(where: \.builtIn), !external.isEmpty else { return "Docked" }
        let lid = displays.contains(where: \.builtIn) || external.count > 1 ? "" : " only"
        return external.count > 2 ? "\(external[0]) and \(external.count - 1) more" : external.joined(separator: " and ") + lid
    }
}

/// What one look at the visible desktops found.
struct TilingDeskObservation {
    /// Connected displays from left to right, without their desktops.
    var displays: [TilingDeskDisplay]
    /// Every normal desktop macOS has now, with its number.
    var desktops: [TilingDesktopLocation: Int]
    var visible: [TilingDesktopLocation: TilingDeskDesktop]
}

struct TilingDeskStore: Codable, Equatable {
    static let key = "TilingDesks.v1"
    static let limit = 12
    var version = 1
    var session: String?
    var desks: [TilingDesk] = []

    subscript(id: String) -> TilingDesk? { desks.first { $0.id == id } }

    mutating func update(_ id: String, _ change: (inout TilingDesk) -> Void) {
        guard let index = desks.firstIndex(where: { $0.id == id }) else { return }
        change(&desks[index])
    }

    /// Replaces the visible desktops and keeps what is known about the others.
    /// Returns false when nothing moved, so an unchanged desk is not rewritten.
    @discardableResult mutating func record(_ observation: TilingDeskObservation, at now: Date = Date()) -> Bool {
        let id = TilingDesk.id(observation.displays.map(\.id))
        guard !observation.displays.isEmpty, !observation.visible.isEmpty else { return false }
        let saved = self[id]
        var desk = saved ?? TilingDesk(displays: [])
        let seen = Set(observation.visible.values.flatMap { $0.windows.compactMap(\.reference) })
        desk.displays = observation.displays.map { live in
            var display = live
            let known = saved?.displays.first { $0.id == live.id }?.desktops ?? []
            display.desktops = observation.desktops.filter { $0.key.displayID == live.id }.sorted { ($0.value, $0.key.desktopID) < ($1.value, $1.key.desktopID) }.map { location, ordinal in
                if var fresh = observation.visible[location] { fresh.ordinal = ordinal; return fresh }
                var desktop = known.first { $0.id == location.desktopID } ?? TilingDeskDesktop(id: location.desktopID, ordinal: ordinal, visited: false)
                desktop.ordinal = ordinal
                // A window is on one desktop. Seen here, it has left the other.
                desktop.windows.removeAll { $0.reference.map(seen.contains) == true }
                return desktop
            }
            return display
        }
        if let saved, saved.displays == desk.displays { return false }
        desk.updated = now
        desks.removeAll { $0.id == id }
        desks.append(desk)
        if desks.count > Self.limit {
            desks = Array(desks.sorted { $0.updated > $1.updated }.prefix(Self.limit))
        }
        return true
    }

    func save(to defaults: UserDefaults) {
        if let data = try? JSONEncoder().encode(self) { defaults.set(data, forKey: Self.key) }
    }

    /// Setups from before 0.11 become desks once. Their own data stays put.
    static func load(from defaults: UserDefaults, session: String?) -> Self {
        guard let data = defaults.data(forKey: key) else {
            return Self(session: session, desks: migrated(TilingSetup.load(from: defaults)))
        }
        guard data.count <= 4_000_000, var store = try? JSONDecoder().decode(Self.self, from: data), store.version == 1 else { return Self(session: session) }
        var ids = Set<String>()
        store.desks = store.desks.filter { $0.isValid && ids.insert($0.id).inserted }
        if store.session == nil || store.session != session { store.forgetWindowIdentities() }
        store.session = session
        return store
    }
    private mutating func forgetWindowIdentities() {
        for desk in desks.indices { for display in desks[desk].displays.indices { for desktop in desks[desk].displays[display].desktops.indices {
            for window in desks[desk].displays[display].desktops[desktop].windows.indices {
                desks[desk].displays[display].desktops[desktop].windows[window].windowID = nil
                desks[desk].displays[display].desktops[desktop].windows[window].processID = nil
            }
        } } }
    }

    static func migrated(_ setups: [TilingSetup]) -> [TilingDesk] {
        var desks: [TilingDesk] = []
        for setup in setups {
            let displays = setup.displays.compactMap { display -> TilingDeskDisplay? in
                let desktops = (display.desktops ?? []).filter(\.verifiedVisibleCapture).compactMap { desktop -> TilingDeskDesktop? in
                    guard let frames = desktop.normalizedFrames, frames.count == desktop.tiles.count else { return nil }
                    let windows = zip(desktop.tiles, frames).enumerated().flatMap { tile, saved in
                        saved.0.map { TilingDeskWindow(path: $0, frame: TilingDeskFrame(saved.1), tile: tile) }
                    }
                    return TilingDeskDesktop(id: desktop.id, ordinal: desktop.ordinal, tiled: true, windows: windows)
                }
                guard !desktops.isEmpty else { return nil }
                return TilingDeskDisplay(id: display.id, name: display.name, builtIn: display.name.hasPrefix("Built-in"), aspect: 1.6, desktops: desktops)
            }
            // A setup missing a display would claim to be a different desk.
            guard displays.count == setup.displays.count, !displays.isEmpty else { continue }
            let desk = TilingDesk(displays: displays, updated: .distantPast)
            if desk.isValid, !desks.contains(where: { $0.id == desk.id }) { desks.append(desk) }
        }
        return Array(desks.prefix(limit))
    }
}

private extension TilingDesk {
    var isValid: Bool {
        !displays.isEmpty && displays.count <= 16 && Set(displays.map(\.id)).count == displays.count && displays.allSatisfy { display in
            !display.id.isEmpty && display.aspect.isFinite && display.aspect > 0.1 && display.aspect < 10 &&
            display.desktops.count <= 64 && Set(display.desktops.map(\.id)).count == display.desktops.count &&
            display.desktops.allSatisfy { desktop in
                TilingDesktopIdentity.isValidSaved(desktop.id) && desktop.ordinal > 0 && desktop.windows.count <= 256 &&
                desktop.windows.allSatisfy { $0.frame.isValid && $0.path.hasPrefix("/") && $0.path.hasSuffix(".app") && ($0.tile ?? 0) >= 0 }
            }
        }
    }
}

// MARK: Finding the windows again

enum TilingDeskMatching {
    struct Slot: Equatable {
        let location: TilingDesktopLocation
        let window: TilingDeskWindow
        let target: CGRect
    }
    /// The same window goes back to its own place. If that window is gone, the
    /// app's nearest spare window takes it. One that still exists on another
    /// desktop is left there, and nothing stands in for it.
    static func match(_ slots: [Slot], among candidates: [WindowCandidate], existing: Set<WindowReference>,
                      reserved: Set<WindowReference>, allowsReplacement: (Slot) -> Bool) -> [Int: WindowReference] {
        var matched: [Int: WindowReference] = [:]
        var used = Set<WindowReference>()
        for (index, slot) in slots.enumerated() {
            guard let reference = slot.window.reference,
                  candidates.contains(where: { $0.reference == reference && $0.path == slot.window.path }), used.insert(reference).inserted else { continue }
            matched[index] = reference
        }
        let open = slots.indices.filter { index in
            matched[index] == nil && allowsReplacement(slots[index]) && slots[index].window.reference.map { !existing.contains($0) } ?? true
        }
        let pairs = open.flatMap { index in
            candidates.filter { $0.path == slots[index].window.path && !used.contains($0.reference) && !reserved.contains($0.reference) }
                .map { (index: index, reference: $0.reference, distance: distance($0.frame, slots[index].target)) }
        }.sorted { ($0.distance, $0.index, $0.reference.id) < ($1.distance, $1.index, $1.reference.id) }
        for pair in pairs where matched[pair.index] == nil && !used.contains(pair.reference) {
            matched[pair.index] = pair.reference; used.insert(pair.reference)
        }
        return matched
    }
    private static func distance(_ frame: CGRect?, _ target: CGRect) -> CGFloat {
        guard let frame else { return .greatestFiniteMagnitude }
        return abs(frame.minX - target.minX) + abs(frame.minY - target.minY) + abs(frame.width - target.width) + abs(frame.height - target.height)
    }
}

// MARK: Progress

/// One restore, from the displays settling until the last desktop is visited.
/// It works from its own copy, so recording a desktop cannot change the plan.
struct TilingDeskRestore {
    private enum Stage: Equatable { case waiting, settling(until: TimeInterval), done }
    /// macOS can hand windows back for a few seconds after a dock connects.
    static let settling: TimeInterval = 8
    static let laterSettling: TimeInterval = 2
    static let openingApps: TimeInterval = 20
    /// How long a window that was elsewhere may still be collected.
    static let collecting: TimeInterval = 120

    let desk: TilingDesk
    /// After sleep nothing usually moved, so there is nothing to announce.
    let quiet: Bool
    private let startedAt: TimeInterval
    private var stages: [TilingDesktopLocation: Stage] = [:]
    private var results: [TilingDesktopLocation: (placed: Int, total: Int)] = [:]
    private var absent: [TilingDesktopLocation: Set<WindowReference>] = [:]
    /// Windows the person moved, or whose app refused. They are left alone.
    private(set) var released: Set<WindowReference> = []
    private(set) var opened: Set<String> = []
    /// Where a window ended up when its app needed a slightly different size.
    private(set) var accepted: [WindowReference: CGRect] = [:]

    init(desk: TilingDesk, quiet: Bool = false, now: TimeInterval) {
        self.desk = desk; self.quiet = quiet; startedAt = now
        for location in desk.locations where desk.desktop(at: location)?.windows.isEmpty == false { stages[location] = .waiting }
    }

    /// The saved desktop for a live one. macOS can give a desktop a new identity;
    /// it is accepted only when one saved and one live desktop are left over.
    func saved(for live: TilingDesktopDescriptor, in catalog: TilingDesktopCatalog) -> TilingDesktopLocation? {
        if desk.desktop(at: live.location) != nil { return live.location }
        let present = Set(catalog.desktops.filter { $0.displayID == live.displayID }.map(\.id))
        let known = Set(desk.displays.first { $0.id == live.displayID }?.desktops.map(\.id) ?? [])
        let lost = known.subtracting(present), new = present.subtracting(known)
        guard lost.count == 1, new == [live.id], let id = lost.first else { return nil }
        return TilingDesktopLocation(displayID: live.displayID, desktopID: id)
    }

    func isWaiting(_ location: TilingDesktopLocation) -> Bool { stages[location] == .waiting }
    /// A desktop is not recorded until its windows are back.
    func isUnfinished(_ location: TilingDesktopLocation) -> Bool { stages[location].map { $0 != .done } ?? false }
    func result(for location: TilingDesktopLocation) -> (placed: Int, total: Int)? { results[location] }

    /// Desktops worth another look, given what is on screen.
    func due(_ visible: [TilingDesktopLocation], windows: Set<WindowReference>, now: TimeInterval) -> [TilingDesktopLocation] {
        visible.filter { location in
            switch stages[location] {
            case .waiting, .settling: true
            case .done: now < startedAt + Self.collecting && !(absent[location] ?? []).subtracting(released).isDisjoint(with: windows)
            case nil: false
            }
        }
    }
    func slots(for location: TilingDesktopLocation) -> [TilingDeskWindow] {
        let windows = (desk.desktop(at: location)?.windows ?? []).filter { $0.reference.map { !released.contains($0) } ?? true }
        guard stages[location] == .done else { return windows }
        return windows.filter { $0.reference.map { absent[location]?.contains($0) == true } ?? false }
    }
    /// Another window of the same app may take a place on the first look only.
    /// Later ones could be windows the person has just opened.
    func allowsReplacement(for window: TilingDeskWindow, at location: TilingDesktopLocation) -> Bool {
        isWaiting(location) || opened.contains(window.path)
    }

    mutating func finishedPass(_ location: TilingDesktopLocation, placed: Int, total: Int, missing: Set<WindowReference>, now: TimeInterval) {
        absent[location] = missing
        if stages[location] == .done {
            // A window collected late counts towards the first result.
            if let result = results[location] { results[location] = (min(result.total, result.placed + placed), result.total) }
            return
        }
        // A window that moves on by itself later was still put back once.
        results[location] = (max(placed, results[location]?.placed ?? 0), total)
        if stages[location] == .waiting {
            let opening = desk.desktop(at: location)?.windows.contains { opened.contains($0.path) } == true
            stages[location] = .settling(until: max(startedAt + Self.settling, now + (opening ? Self.openingApps : Self.laterSettling)))
        }
    }
    mutating func opened(_ path: String) { opened.insert(path) }
    mutating func accept(_ frames: [WindowReference: CGRect]) { accepted.merge(frames) { _, latest in latest } }
    mutating func release(_ reference: WindowReference) { released.insert(reference) }
    /// The person took over these desktops.
    mutating func end(_ locations: [TilingDesktopLocation]) {
        for location in locations where stages[location] != nil { stages[location] = .done; absent[location] = [] }
    }
    /// Returns the desktops that have just settled.
    mutating func settle(now: TimeInterval) -> [TilingDesktopLocation] {
        let settled = stages.compactMap { location, stage in
            if case .settling(let until) = stage, now >= until { location } else { nil }
        }
        for location in settled { stages[location] = .done }
        return settled
    }
    var settling: Bool { stages.values.contains { if case .settling = $0 { true } else { false } } }
    var waiting: Set<TilingDesktopLocation> { Set(stages.filter { $0.value == .waiting }.keys) }
    func finished(now: TimeInterval) -> Bool {
        stages.values.allSatisfy { $0 == .done } && (now >= startedAt + Self.collecting || absent.values.allSatisfy { $0.subtracting(released).isEmpty })
    }
    var total: (placed: Int, total: Int) { results.values.reduce((0, 0)) { ($0.0 + $1.placed, $0.1 + $1.total) } }
}

/// What the panel shows while a desk goes back.
struct TilingDeskProgress: Equatable {
    struct Row: Equatable, Identifiable {
        enum State: Equatable { case next, restoring, done(placed: Int, total: Int) }
        let id: String
        let name: String
        let builtIn: Bool
        var state: State
    }
    var rows: [Row]
    var otherDesktops: Int
    var placing: Bool { rows.contains { if case .done = $0.state { false } else { true } } }
}
