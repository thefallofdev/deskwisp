import Cocoa
import ApplicationServices

struct TilingDesktopLocation: Hashable {
    let displayID: String
    let desktopID: String
}

struct TilingDesktopDescriptor: Equatable, Identifiable {
    let id: String
    let runtimeID: UInt64
    let displayID: String
    let ordinal: Int
    let isCurrent: Bool
    let orientation: String
    var location: TilingDesktopLocation { .init(displayID: displayID, desktopID: id) }
    var settingsKey: String { displayID + "/" + String(runtimeID) + "/" + orientation }
}

struct TilingDesktopCatalog: Equatable {
    let displays: [DisplayChoice]
    let desktops: [TilingDesktopDescriptor]

    @MainActor static func current() -> Self? {
        let managed = SLSCopyManagedDisplaySpaces(cid).takeRetainedValue() as? [[String: Any]] ?? []
        return parse(managedDisplays: managed, displays: DisplayChoice.current())
    }

    // Kept value-only so missing identity and shared-Space behavior can be
    // verified without changing desktops or touching application windows.
    static func parse(managedDisplays managed: [[String: Any]], displays: [DisplayChoice]) -> Self? {
        guard !managed.isEmpty, !displays.isEmpty else { return nil }
        var desktops: [TilingDesktopDescriptor] = []
        for display in displays {
            let entry: [String: Any]
            if let match = managed.first(where: { ($0["Display Identifier"] as? String) == display.id }) {
                entry = match
            } else if managed.count == 1 {
                // With separate Spaces disabled, all physical displays share
                // one managed list. Each still has its own geometry/settings.
                entry = managed[0]
            } else { return nil }
            guard let spaces = entry["Spaces"] as? [[String: Any]],
                  let current = (entry["Current Space"] as? [String: Any])?["id64"] as? NSNumber else { return nil }
            var ordinal = 0
            var ids = Set<String>()
            var runtimeIDs = Set<UInt64>()
            for space in spaces {
                guard let type = space["type"] as? NSNumber else { return nil }
                guard type.intValue == 0 else { continue } // Full-screen Spaces are not normal desktops.
                guard let nativeIdentity = space["uuid"] as? String,
                      let number = space["id64"] as? NSNumber, number.uint64Value > 0,
                      runtimeIDs.insert(number.uint64Value).inserted else { return nil }
                let identity: String
                if nativeIdentity.isEmpty { identity = TilingDesktopIdentity.nativeDefault }
                else {
                    guard UUID(uuidString: nativeIdentity) != nil else { return nil }
                    identity = nativeIdentity
                }
                guard ids.insert(identity).inserted else { return nil }
                ordinal += 1
                desktops.append(.init(id: identity, runtimeID: number.uint64Value, displayID: display.id,
                                      ordinal: ordinal, isCurrent: current.uint64Value == number.uint64Value,
                                      orientation: display.frame.height > display.frame.width ? "portrait" : "landscape"))
            }
            guard ordinal > 0 else { return nil }
        }
        return Self(displays: displays, desktops: desktops)
    }

    func currentDesktop(for displayID: String) -> TilingDesktopDescriptor? {
        desktops.first { $0.displayID == displayID && $0.isCurrent }
    }
    func hasSameTopology(as other: Self) -> Bool {
        func topology(_ values: [TilingDesktopDescriptor]) -> [TilingDesktopDescriptor] {
            values.map { .init(id: $0.id, runtimeID: $0.runtimeID, displayID: $0.displayID, ordinal: $0.ordinal, isCurrent: false, orientation: $0.orientation) }
        }
        return displays == other.displays && topology(desktops) == topology(other.desktops)
    }
    func locations(for spaceIDs: [UInt64], frame: CGRect) -> [TilingDesktopLocation] {
        guard let display = displays.first(where: { LayoutDetection.belongs(frame, to: $0.frame, allScreens: displays.map(\.frame)) }) else { return [] }
        let spaces = Set(spaceIDs)
        return desktops.filter { $0.displayID == display.id && spaces.contains($0.runtimeID) }.map(\.location)
    }
    func coverage(of setup: TilingSetup) -> TilingSetupCoverage {
        let current = Set(desktops.map(\.location))
        let captured = Set(setup.displays.flatMap { display in
            (display.desktops ?? []).filter(\.verifiedVisibleCapture).map { TilingDesktopLocation(displayID: display.id, desktopID: $0.id) }
        })
        return .init(captured: current.intersection(captured), uncaptured: current.subtracting(captured), unavailable: captured.subtracting(current))
    }
}

struct TilingSetupCoverage: Equatable {
    let captured: Set<TilingDesktopLocation>
    let uncaptured: Set<TilingDesktopLocation>
    let unavailable: Set<TilingDesktopLocation>
    var isComplete: Bool { uncaptured.isEmpty && unavailable.isEmpty }
}

struct TilingWorkspaceSnapshot {
    let catalog: TilingDesktopCatalog
    let windows: [WindowArranger.Window]
    let locationsByWindow: [WindowReference: [TilingDesktopLocation]]
    let hiddenAppPaths: Set<String>
    let unmappedWindows: [WindowReference]
    var desktops: [WindowReference: [TilingDesktopLocation]] { locationsByWindow }
}

enum TilingWorkspaceReadPolicy {
    enum WindowDecision { case skip, inspect, unreadable }

    static func windowDecision(reference: WindowReference?, applicationPID: Int32, visible: Set<WindowReference>, standard: Bool?) -> WindowDecision {
        if let reference, !visible.contains(reference) { return .skip }
        if standard == false { return .skip }
        guard let reference else { return standard == true ? .unreadable : .skip }
        guard reference.pid == applicationPID, standard == true else { return .unreadable }
        return .inspect
    }

    static func isComplete(before: Set<WindowReference>, after: Set<WindowReference>, applicationPIDs: Set<Int32>, unreadable: Bool) -> Bool {
        !unreadable && before.filter { applicationPIDs.contains($0.pid) } == after.filter { applicationPIDs.contains($0.pid) }
    }
}

extension WindowArranger {
    // AX window enumeration is limited to the currently visible desktops.
    // A guide combines these verified captures after the owner visits each
    // desktop. The catalog lists other desktops, but never asserts they empty.
    func scanWorkspaceForSetup() async -> TilingWorkspaceSnapshot? {
        guard AXIsProcessTrusted(), let catalog = TilingDesktopCatalog.current() else { return nil }
        let ownPID = ProcessInfo.processInfo.processIdentifier
        let regularApplications = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular && $0.processIdentifier != ownPID && $0.bundleURL != nil }
        let hiddenAppPaths = Set(regularApplications.filter(\.isHidden).compactMap { $0.bundleURL?.path })
        let applications = regularApplications.compactMap { app -> TilingAXWorker.ApplicationSnapshot? in
            guard !app.isHidden, let path = app.bundleURL?.path else { return nil }
            return .init(pid: app.processIdentifier, path: path)
        }
        let scanned = await tilingWorker.scan(applications: applications, primaryTop: NSScreen.screens.first?.frame.maxY ?? 0,
                                             screens: catalog.displays.map(\.frame), verifyingVisibleWorkspace: true)
        // A display/desktop was added, removed or reordered while AX replied.
        // Fail without saving an apparently complete but mixed snapshot.
        guard !scanned.workspaceIncomplete, let after = TilingDesktopCatalog.current(), after == catalog else { return nil }
        let afterApplications = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular && $0.processIdentifier != ownPID && $0.bundleURL != nil }
        let pathsByPID = Dictionary(uniqueKeysWithValues: regularApplications.compactMap { app in app.bundleURL.map { (app.processIdentifier, $0.path) } })
        let afterPathsByPID = Dictionary(uniqueKeysWithValues: afterApplications.compactMap { app in app.bundleURL.map { (app.processIdentifier, $0.path) } })
        let afterHidden = Set(afterApplications.filter(\.isHidden).compactMap { $0.bundleURL?.path })
        guard pathsByPID == afterPathsByPID, hiddenAppPaths == afterHidden else { return nil }
        let windows = scanned.windows.map { Window(element: $0.element, id: $0.reference.id, pid: $0.reference.pid, path: $0.path, frame: $0.frame) }
        let visibleLocations = Set(catalog.desktops.filter(\.isCurrent).map(\.location))
        let locations = Dictionary(uniqueKeysWithValues: windows.map { window in
            (window.reference, catalog.locations(for: scanned.workspaceSpaces[window.reference] ?? [], frame: window.frame).filter { visibleLocations.contains($0) })
        })
        return .init(catalog: catalog, windows: windows, locationsByWindow: locations, hiddenAppPaths: hiddenAppPaths,
                     unmappedWindows: windows.filter { locations[$0.reference]?.isEmpty != false }.map(\.reference))
    }
}

enum TilingWorkspaceBaseline {
    // CG can identify windows on other Spaces even when AX cannot enumerate
    // their document objects yet. These identities are only a frozen admission
    // baseline; they are not evidence of tile eligibility or saved coverage.
    @MainActor static func capture() -> [TilingAdmission.Candidate]? {
        let ownPID = ProcessInfo.processInfo.processIdentifier
        let applications = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular && $0.processIdentifier != ownPID && $0.bundleURL != nil }
        let byPID = Dictionary(uniqueKeysWithValues: applications.map { ($0.processIdentifier, $0) })
        guard let info = CGWindowListCopyWindowInfo([.optionAll, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else { return nil }
        var seen = Set<WindowReference>()
        return info.compactMap { item -> TilingAdmission.Candidate? in
            guard (item[kCGWindowLayer as String] as? Int) == 0,
                  let number = item[kCGWindowNumber as String] as? NSNumber,
                  let owner = item[kCGWindowOwnerPID as String] as? NSNumber,
                  let app = byPID[owner.int32Value], let path = app.bundleURL?.path else { return nil }
            let reference = WindowReference(id: number.uint32Value, pid: owner.int32Value)
            guard reference.id > 0, seen.insert(reference).inserted else { return nil }
            return TilingAdmissionEnvironment.candidate(reference: reference, path: path)
        }.sorted { ($0.reference.pid, $0.reference.id) < ($1.reference.pid, $1.reference.id) }
    }
}

enum TilingWorkspaceGrouping {
    struct Candidate {
        let reference: WindowReference
        let path: String
        let frame: CGRect
    }
    struct Tile {
        let references: [WindowReference]
        let paths: [String]
        let frame: CGRect
    }
    // Compare actual frames rather than application names. Two different
    // document windows can belong to the same stack without becoming one slot.
    static func group(_ candidates: [Candidate], in area: CGRect, settings: TilingScreenSettings) -> [Tile]? {
        guard candidates.count <= 4096, Set(candidates.map(\.reference)).count == candidates.count,
              candidates.allSatisfy({ valid($0.frame) }) else { return nil }
        var groups: [[Candidate]] = []
        let ordered = candidates.sorted {
            if $0.frame != $1.frame { return spatialKey($0.frame) < spatialKey($1.frame) }
            return ($0.reference.pid, $0.reference.id) < ($1.reference.pid, $1.reference.id)
        }
        for candidate in ordered {
            if let index = groups.firstIndex(where: { sameTile(candidate, $0[0]) }) { groups[index].append(candidate) }
            else { groups.append([candidate]) }
        }
        guard groups.count <= 64, groups.allSatisfy({ $0.count <= 64 }) else { return nil }
        var tiles = groups.map { group in
            let first = group[0].frame
            let frame = CGRect(x: first.minX, y: first.minY, width: group.map(\.frame.width).max() ?? first.width,
                               height: group.map(\.frame.height).max() ?? first.height)
            return Tile(references: group.map(\.reference), paths: group.map(\.path), frame: frame)
        }
        let standard = TilingGeometry.frames(in: area, settings: settings, count: tiles.count)
        if !tiles.isEmpty && standard.count == tiles.count {
            var used = Set<Int>()
            var matches: [(Int, Tile)] = []
            for tile in tiles {
                guard let index = standard.indices.first(where: { index in
                    !used.contains(index) && matchesStandard(tile, frame: standard[index])
                }) else { return fallbackOrder(tiles, settings: settings) }
                used.insert(index); matches.append((index, tile))
            }
            tiles = matches.sorted { $0.0 < $1.0 }.map(\.1)
        }
        return fallbackOrder(tiles, settings: settings)
    }
    private static func fallbackOrder(_ tiles: [Tile], settings: TilingScreenSettings) -> [Tile] {
        guard settings.layout == .grid, tiles.count == 4 else { return tiles }
        let byColumn = tiles.sorted { $0.frame.midX < $1.frame.midX }
        let left = Array(byColumn.prefix(2)).sorted { $0.frame.midY > $1.frame.midY }
        let right = Array(byColumn.suffix(2)).sorted { $0.frame.midY > $1.frame.midY }
        guard left.map(\.frame.maxX).max()! <= right.map(\.frame.minX).min()! + 4,
              left[0].frame.minY >= left[1].frame.maxY - 4,
              right[0].frame.minY >= right[1].frame.maxY - 4 else { return tiles }
        return [left[0], right[0], right[1], left[1]]
    }
    private static func matchesStandard(_ tile: Tile, frame: CGRect) -> Bool {
        guard abs(tile.frame.minX - frame.minX) <= 4, abs(tile.frame.minY - frame.minY) <= 4 else { return false }
        let tolerance: CGFloat = tile.paths.allSatisfy { $0 == "/System/Applications/Utilities/Terminal.app" } ? 20 : 4
        return tile.frame.width <= frame.width + 4 && tile.frame.height <= frame.height + 4 &&
            frame.width - tile.frame.width <= tolerance && frame.height - tile.frame.height <= tolerance
    }
    private static func sameTile(_ first: Candidate, _ second: Candidate) -> Bool {
        let a = first.frame, b = second.frame
        guard abs(a.minX - b.minX) <= 4, abs(a.minY - b.minY) <= 4 else { return false }
        func fits(_ a: CGFloat, _ b: CGFloat) -> Bool {
            if abs(a - b) <= 4 { return true }
            guard abs(a - b) <= 20 else { return false }
            let smaller = a < b ? first : second
            return smaller.path == "/System/Applications/Utilities/Terminal.app"
        }
        return fits(a.width, b.width) && fits(a.height, b.height)
    }
    private static func valid(_ frame: CGRect) -> Bool {
        [frame.minX, frame.minY, frame.width, frame.height].allSatisfy(\.isFinite) && frame.width > 0 && frame.height > 0
    }
    private static func spatialKey(_ frame: CGRect) -> (CGFloat, CGFloat, CGFloat, CGFloat) {
        (-frame.maxY, frame.minX, frame.width, frame.height)
    }
}
