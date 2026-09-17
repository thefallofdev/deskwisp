import Foundation

struct WindowReference: Hashable {
    let id: UInt32
    let pid: Int32
}

struct WindowCandidate {
    let reference: WindowReference
    let path: String
}

enum WindowSelection {
    enum Failure: Error, Equatable {
        case unassigned, missing(String), ambiguous(String), rememberedMissing(String)
        var retryable: Bool {
            switch self { case .missing, .rememberedMissing: true; default: false }
        }
        var message: String {
            switch self {
            case .unassigned: "Add an app to every slot first."
            case .missing(let name): "Show \(name) on a visible desktop, then choose Move & align. Minimized, hidden and full-screen windows are excluded."
            case .ambiguous(let name): "\(name) has several windows. Use current windows on their display to remember the intended windows, then choose the destination."
            case .rememberedMissing(let name): "The remembered \(name) window is unavailable. Show it on a visible desktop, or use current windows again if it closed."
            }
        }
    }

    // Resolve every slot before moving any window. A remembered identity is
    // never silently replaced by another document from the same application.
    static func resolve(_ apps: [String?], among candidates: [WindowCandidate], remembered: [WindowReference]? = nil) throws -> [WindowReference] {
        guard !apps.isEmpty, apps.allSatisfy({ $0 != nil }) else { throw Failure.unassigned }
        var selected: [WindowReference] = []
        for (slot, path) in apps.enumerated() {
            guard let path else { throw Failure.unassigned }
            let name = URL(fileURLWithPath: path).deletingPathExtension().lastPathComponent
            let matches = candidates.filter { $0.path == path && !selected.contains($0.reference) }
            if let remembered {
                guard remembered.indices.contains(slot), let exact = matches.first(where: { $0.reference == remembered[slot] }) else { throw Failure.rememberedMissing(name) }
                selected.append(exact.reference)
            } else {
                guard matches.count == 1 else { throw matches.isEmpty ? Failure.missing(name) : Failure.ambiguous(name) }
                selected.append(matches[0].reference)
            }
        }
        return selected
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
