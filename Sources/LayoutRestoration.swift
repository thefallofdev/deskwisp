import Foundation

struct WindowReference: Hashable {
    let id: UInt32
    let pid: Int32
}

struct WindowCandidate {
    let reference: WindowReference
    let path: String
    var frame: CGRect? = nil
}

enum WindowSelection {
    enum Failure: Error, Equatable {
        case unassigned, missing(String), ambiguous(String)
        var retryable: Bool {
            switch self { case .missing: true; default: false }
        }
        var message: String {
            switch self {
            case .unassigned: "Add an app to every slot first."
            case .missing(let name): "Show \(name) on a visible desktop, then choose Move & align. Minimized, hidden and full-screen windows are excluded."
            case .ambiguous(let name): "\(name) has several windows. Use current windows on their display to remember the intended windows, then choose the destination."
            }
        }
    }

    // Resolve every slot before moving any window. Remembered windows keep their
    // own slots. A window that was closed and reopened has a new identity, so
    // remaining slots take the same app's window nearest to the saved position.
    static func resolve(_ apps: [String?], among candidates: [WindowCandidate], remembered: [WindowReference]? = nil,
                        targets: [CGRect]? = nil) throws -> [WindowReference] {
        guard !apps.isEmpty, apps.allSatisfy({ $0 != nil }) else { throw Failure.unassigned }
        let paths = apps.compactMap { $0 }
        var selected: [Int: WindowReference] = [:]
        var used: Set<WindowReference> = []
        if let remembered {
            for (slot, path) in paths.enumerated() where remembered.indices.contains(slot) {
                let reference = remembered[slot]
                if candidates.contains(where: { $0.reference == reference && $0.path == path }), used.insert(reference).inserted { selected[slot] = reference }
            }
        }
        for path in Set(paths).sorted() {
            let slots = paths.indices.filter { paths[$0] == path && selected[$0] == nil }
            guard !slots.isEmpty else { continue }
            let name = URL(fileURLWithPath: path).deletingPathExtension().lastPathComponent
            let available = candidates.filter { $0.path == path && !used.contains($0.reference) }
            guard available.count >= slots.count else { throw Failure.missing(name) }
            let positioned = targets?.count == paths.count && available.allSatisfy { $0.frame != nil }
            guard positioned else {
                // Without positions, only a choice between spare windows is a guess.
                guard available.count == slots.count else { throw Failure.ambiguous(name) }
                for (slot, window) in zip(slots, available) { selected[slot] = window.reference; used.insert(window.reference) }
                continue
            }
            let pairs = slots.flatMap { slot in available.map { (slot: slot, window: $0, distance: distance($0.frame!, targets![slot])) } }
                .sorted { ($0.distance, $0.slot, $0.window.reference.id) < ($1.distance, $1.slot, $1.window.reference.id) }
            for pair in pairs where selected[pair.slot] == nil && !used.contains(pair.window.reference) {
                selected[pair.slot] = pair.window.reference; used.insert(pair.window.reference)
            }
        }
        return paths.indices.compactMap { selected[$0] }
    }
    private static func distance(_ first: CGRect, _ second: CGRect) -> CGFloat {
        abs(first.minX - second.minX) + abs(first.minY - second.minY) + abs(first.width - second.width) + abs(first.height - second.height)
    }
}

// Value-only state machine, driven by screen notifications and the existing
// status poll. Startup, resolution changes and display renumbering are not docks.
struct DisplayReconnectTracker {
    private var previous: [DisplayChoice]?
    private var pending: Set<String> = []
    private var changedAt: TimeInterval = 0
    func isSettled(at now: TimeInterval) -> Bool { now - changedAt >= 2 }
    mutating func cancelPending() { pending.removeAll() }

    mutating func update(_ displays: [DisplayChoice], enabled: Bool, now: TimeInterval) -> Set<String> {
        let ids = Set(displays.map(\.id))
        if let previous, previous != displays {
            pending.formUnion(ids.subtracting(previous.map(\.id)))
            changedAt = now
        }
        previous = displays
        pending.formIntersection(ids)
        guard enabled else { pending.removeAll(); return [] }
        guard isSettled(at: now) else { return [] }
        let ready = pending
        pending.removeAll()
        return ready
    }
}

enum AutomaticLayouts {
    // Duplicate target layouts and shared apps could fight over the same window.
    // Refuse those configurations rather than relying on saved-array order.
    static func conflicts(_ layout: LayoutPreset, in layouts: [LayoutPreset], connected: Set<String>) -> Bool {
        let apps = Set(layout.apps.compactMap { $0 })
        return layouts.contains { other in
            other.id != layout.id && other.restoreOnReconnect == true &&
            other.displayID.map(connected.contains) == true &&
            (other.displayID == layout.displayID || !apps.isDisjoint(with: other.apps.compactMap { $0 }))
        }
    }
}
