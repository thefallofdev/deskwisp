import Foundation

// The arrangement as it stood before a change. Frames alone are not enough:
// with tiling on, the next reflow would put the change straight back.
struct TilingUndoBaseline {
    let id = UUID()
    var assignments: [String: TilingAssignment]
    var desktops: [String: String]
    var settings: [String: TilingScreenSettings]

    /// False when a display was not tiled yet, so undoing also ends tiling.
    func arranged(_ displays: Set<String>, on current: [String: String]) -> Bool {
        displays.allSatisfy { assignments[$0] != nil && desktops[$0] != nil && desktops[$0] == current[$0] }
    }
}

struct TilingUndoHistory<Item> {
    struct Step {
        var items: [WindowReference: Item]
        let baseline: TilingUndoBaseline?
        fileprivate var latestBaseline: UUID?
        fileprivate var recordedAt: TimeInterval
    }
    static var limit: Int { 20 }
    // A slider or a quick follow-up pass belongs to the change that began it.
    static var joiningPeriod: TimeInterval { 1 }
    private(set) var steps: [Step] = []
    var isEmpty: Bool { steps.isEmpty }

    mutating func record(_ items: [WindowReference: Item], baseline: TilingUndoBaseline?, at now: TimeInterval) {
        guard !items.isEmpty else { return }
        if let last = steps.last, last.latestBaseline == baseline?.id || now - last.recordedAt <= Self.joiningPeriod {
            steps[steps.count - 1].items.merge(items) { earliest, _ in earliest }
            steps[steps.count - 1].latestBaseline = baseline?.id
            steps[steps.count - 1].recordedAt = now
            return
        }
        steps.append(Step(items: items, baseline: baseline, latestBaseline: baseline?.id, recordedAt: now))
        if steps.count > Self.limit { steps.removeFirst(steps.count - Self.limit) }
    }

    // Windows on other desktops cannot be moved, so their steps wait there.
    mutating func take(visible: Set<WindowReference>) -> Step? {
        guard let index = steps.lastIndex(where: { !visible.isDisjoint(with: $0.items.keys) }) else { return nil }
        return steps.remove(at: index)
    }
    mutating func removeAll() { steps.removeAll() }
}
