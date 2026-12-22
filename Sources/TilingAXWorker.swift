import Cocoa
import ApplicationServices

struct TilingMembershipSnapshot: Equatable {
    var windows: [WindowReference: String] = [:]
    var workAreas: [String: CGRect] = [:]
}

struct TilingMembershipTracker {
    private(set) var snapshot: TilingMembershipSnapshot?
    func needsReflow(_ observed: TilingMembershipSnapshot) -> Bool { snapshot != observed }
    mutating func commit(_ reconciled: TilingMembershipSnapshot, displays: Set<String>) {
        var committed = snapshot ?? TilingMembershipSnapshot()
        let connected = Set(reconciled.workAreas.keys)
        committed.windows = committed.windows.filter { connected.contains($0.value) && !displays.contains($0.value) }
        committed.workAreas = committed.workAreas.filter { connected.contains($0.key) && !displays.contains($0.key) }
        for (reference, display) in reconciled.windows where displays.contains(display) { committed.windows[reference] = display }
        for (display, frame) in reconciled.workAreas where displays.contains(display) { committed.workAreas[display] = frame }
        snapshot = committed
    }
    mutating func reset() { snapshot = nil }
}

struct TilingDisplayTransition {
    private(set) var displays: [DisplayChoice]
    private(set) var settlesAt: TimeInterval?

    init(displays: [DisplayChoice] = []) {
        self.displays = displays
    }

    // A dock can report its displays and usable frames in several steps.
    // Count the quiet interval from the most recent distinct snapshot.
    mutating func observe(_ displays: [DisplayChoice], now: TimeInterval, force: Bool = false) -> Bool {
        guard force || displays != self.displays else { return false }
        self.displays = displays
        settlesAt = now + 0.8
        return true
    }

    mutating func finish(now: TimeInterval) -> Bool {
        guard let settlesAt, now >= settlesAt else { return false }
        self.settlesAt = nil
        return true
    }

    mutating func cancel() {
        settlesAt = nil
    }
}

enum TilingWindowEventPolicy {
    // Unknown creation metadata gets a read-only membership check. A menu,
    // dialog, sheet or panel with a known role never becomes a document tile.
    static func standardWindow(role: String?, subrole: String?) -> Bool? {
        guard let role else { return nil }
        guard role == kAXWindowRole else { return false }
        guard let subrole else { return nil }
        return subrole == kAXStandardWindowSubrole
    }
    static func inspectCreation(isStandard: Bool?) -> Bool { isStandard != false }
    static func acceptGeometryReply(captured: CGRect, current: CGRect?, busy: Bool) -> Bool {
        !busy && current == captured
    }
}

enum TilingPointerOcclusion {
    struct Window {
        let frame: CGRect
        let isVisible: Bool
        let ignoresMouseEvents: Bool
    }
    static func blocksExternalHitTest(at point: CGPoint, ownWindows: [Window]) -> Bool {
        ownWindows.contains { $0.isVisible && !$0.ignoresMouseEvents && $0.frame.contains(point) }
    }
}

enum TilingReflowScheduling: Equatable {
    case ignore, afterCurrentPass, dispatch
    static func forced(running: Bool, applyingSetup: Bool, busy: Bool, alreadyQueued: Bool) -> Self {
        guard running, !applyingSetup else { return .ignore }
        if busy { return .afterCurrentPass }
        return alreadyQueued ? .ignore : .dispatch
    }
}

struct TilingReflowRequests {
    enum Scope: Equatable {
        case all, display(String)
        var displayID: String? { if case .display(let id) = self { id } else { nil } }
    }
    private var pending: [Scope] = []
    var isEmpty: Bool { pending.isEmpty }
    mutating func enqueue(displayID: String?) {
        guard let displayID else { pending = [.all]; return }
        guard !pending.contains(.all) else { return }
        let request = Scope.display(displayID)
        if !pending.contains(request) { pending.append(request) }
    }
    mutating func take() -> Scope? { pending.isEmpty ? nil : pending.removeFirst() }
    mutating func cancel() { pending.removeAll() }
}

// A click must win over automatic movement, but the pass it stops still has to
// finish once the button is up. Otherwise the desk stays partly arranged.
struct TilingPointerInterruption {
    private var pending = false
    mutating func pressed(running: Bool, applyingSetup: Bool, busy: Bool, queued: Bool) {
        if running && !applyingSetup && (busy || queued) { pending = true }
    }
    mutating func released() -> Bool { defer { pending = false }; return pending }
}

struct TilingPointerCapture {
    private(set) var generation: UInt64 = 0
    mutating func begin(ownInterface: Bool, busy: Bool = false) -> UInt64? {
        invalidate()
        return ownInterface || busy ? nil : generation
    }
    mutating func invalidate() { generation &+= 1 }
    func accepts(_ generation: UInt64, buttonDown: Bool) -> Bool { self.generation == generation && buttonDown }
    func isCurrent(_ generation: UInt64) -> Bool { self.generation == generation }
}

enum TilingMinimumLearning {
    static func constrainedSize(before: CGRect, requested: CGRect, actual: CGRect, minimum: CGSize, screenSize: CGSize?) -> CGSize {
        guard let screenSize, screenSize.width.isFinite, screenSize.height.isFinite else { return minimum }
        func axis(before: CGFloat, requested: CGFloat, actual: CGFloat, minimum: CGFloat, available: CGFloat) -> CGFloat {
            // A position-only change or an unchanged old full-height window
            // is not evidence that the app accepted a resize and hit a limit.
            guard before > requested + 4, actual < before - 4, actual > requested + 4,
                  actual < available * 0.95 else { return minimum }
            return max(minimum, actual)
        }
        return CGSize(width: axis(before: before.width, requested: requested.width, actual: actual.width, minimum: minimum.width, available: screenSize.width),
                      height: axis(before: before.height, requested: requested.height, actual: actual.height, minimum: minimum.height, available: screenSize.height))
    }
    static func increased(_ current: CGSize, from previous: CGSize) -> Bool {
        current.width > previous.width + 4 || current.height > previous.height + 4
    }
}

enum TilingMinimumCache {
    // v1 mixed actual app limits with unchanged pre-resize dimensions. Keep
    // that derived cache untouched and relearn native/confirmed limits safely.
    static let key = "TilingMinimums.v2"
    static func load(from defaults: UserDefaults) -> [String: CGSize] {
        guard let saved = defaults.dictionary(forKey: key) as? [String: [Double]] else { return [:] }
        return saved.reduce(into: [:]) { result, entry in
            let (path, size) = entry
            guard size.count == 2, size.allSatisfy({ $0.isFinite && $0 >= 0 && $0 < 20000 }) else { return }
            result[path] = CGSize(width: size[0], height: size[1])
        }
    }
    static func save(_ minimums: [String: CGSize], to defaults: UserDefaults) {
        defaults.set(minimums.mapValues { [Double($0.width), Double($0.height)] }, forKey: key)
    }
}

enum TilingStackPresentation {
    static func recording(_ reference: WindowReference, in previous: [[WindowReference]]) -> [[WindowReference]] {
        var stacks = previous
        guard let tile = stacks.firstIndex(where: { $0.contains(reference) }), let index = stacks[tile].firstIndex(of: reference) else { return stacks }
        stacks[tile].remove(at: index)
        stacks[tile].insert(reference, at: 0)
        return stacks
    }
    static func frontsToRaise(previous: [[WindowReference]], next: [[WindowReference]]) -> [WindowReference] {
        next.compactMap { stack in
            guard let front = stack.first else { return nil }
            guard let prior = previous.first(where: { $0.contains(front) }) else { return stack.count > 1 ? front : nil }
            if prior.first != front { return front }
            return stack.count > 1 && !Set(stack).isSubset(of: Set(prior)) ? front : nil
        }
    }
}

// Cancellation is checked between cross-process messages and before every
// frame write. Its only shared mutable value is protected by this lock.
final class TilingCancellationToken: @unchecked Sendable {
    private let lock = NSLock()
    private var cancelled = false
    var isCancelled: Bool { lock.lock(); defer { lock.unlock() }; return cancelled }
    func cancel() { lock.lock(); cancelled = true; lock.unlock() }
}

// Queue-confined ordering policy: a late cancellation cannot roll back a more
// recent transaction or an explicit Undo that has already restored the desk.
struct TilingMutationPolicy {
    private(set) var revision: UInt64 = 0
    mutating func beginMutation() -> UInt64 { revision &+= 1; return revision }
    func mayRollback(_ transaction: UInt64) -> Bool { revision == transaction }
    static func frameIsUnchanged(_ actual: CGRect, lastCommanded: CGRect?) -> Bool {
        guard let lastCommanded else { return false }
        return abs(actual.minX - lastCommanded.minX) <= 4 && abs(actual.minY - lastCommanded.minY) <= 4 &&
            abs(actual.width - lastCommanded.width) <= 4 && abs(actual.height - lastCommanded.height) <= 4
    }
}

enum TilingTerminalQuantization {
    struct RecoveryPlan: Equatable {
        let originalTile: CGRect
        let initialActual: CGRect
        let finalRequest: CGRect
        let interior: CGRect?
        let minimum: CGSize

        func acceptsInterior(_ actual: CGRect, path: String) -> Bool {
            guard let interior, TilingTerminalQuantization.bounded(actual, requested: interior, path: path),
                  TilingTerminalQuantization.withinTile(actual, requested: originalTile, minimum: minimum, path: path) else { return false }
            let widthShrinks = interior.width < finalRequest.width - 4
            let heightShrinks = interior.height < finalRequest.height - 4
            return (widthShrinks ? actual.width < finalRequest.width - 4 : abs(actual.width - finalRequest.width) <= 4) &&
                (heightShrinks ? actual.height < finalRequest.height - 4 : abs(actual.height - finalRequest.height) <= 4)
        }
    }
    static let applicationPath = "/System/Applications/Utilities/Terminal.app"
    static func isTerminal(_ path: String) -> Bool {
        URL(fileURLWithPath: path).standardizedFileURL.path == applicationPath
    }
    static func bounded(_ actual: CGRect, requested: CGRect, path: String) -> Bool {
        guard isTerminal(path), [actual.minX, actual.minY, actual.width, actual.height,
              requested.minX, requested.minY, requested.width, requested.height].allSatisfy(\.isFinite),
              actual.width > 0, actual.height > 0, requested.width > 0, requested.height > 0 else { return false }
        return abs(actual.minX - requested.minX) <= 4 && abs(actual.minY - requested.minY) <= 4 &&
            abs(actual.width - requested.width) <= 20 && abs(actual.height - requested.height) <= 20
    }
    static func fits(_ actual: CGRect, requested: CGRect, minimum: CGSize, path: String) -> Bool {
        bounded(actual, requested: requested, path: path) && withinTile(actual, requested: requested, minimum: minimum, path: path)
    }
    private static func withinTile(_ actual: CGRect, requested: CGRect, minimum: CGSize, path: String) -> Bool {
        isTerminal(path) && minimum.width.isFinite && minimum.height.isFinite && minimum.width > 0 && minimum.height > 0 &&
            abs(actual.minX - requested.minX) <= 4 && abs(actual.minY - requested.minY) <= 4 &&
            actual.width >= minimum.width && actual.height >= minimum.height &&
            actual.width <= requested.width + 4 && actual.height <= requested.height + 4 &&
            actual.maxX <= requested.maxX + 4 && actual.maxY <= requested.maxY + 4
    }
    static func smallerRequest(actual: CGRect, requested: CGRect, minimum: CGSize, path: String) -> CGRect? {
        guard bounded(actual, requested: requested, path: path), minimum.width.isFinite, minimum.height.isFinite,
              minimum.width > 0, minimum.height > 0,
              requested.width >= minimum.width, requested.height >= minimum.height else { return nil }
        var smaller = requested
        if actual.width > requested.width + 4 { smaller.size.width = max(minimum.width, min(requested.width - 5, actual.width - 20)) }
        if actual.height > requested.height + 4 { smaller.size.height = max(minimum.height, min(requested.height - 5, actual.height - 20)) }
        guard requested.width - smaller.width > 4 || requested.height - smaller.height > 4 else { return nil }
        return smaller
    }
    static func recoveryPlan(actual: CGRect, requested: CGRect, minimum: CGSize, path: String) -> RecoveryPlan? {
        guard let finalRequest = smallerRequest(actual: actual, requested: requested, minimum: minimum, path: path) else { return nil }
        let interior = TilingShrinkRecovery.intermediateFrame(before: actual, requested: finalRequest, actual: actual, minimum: minimum)
        return RecoveryPlan(originalTile: requested, initialActual: actual, finalRequest: finalRequest, interior: interior, minimum: minimum)
    }
}

// A single old frame is not evidence of an app's minimum size. Wait for the
// requested frame, or for repeated geometry that remains stable at the bounded
// deadline. AX errors are considered separately from the observed geometry.
struct TilingFrameSettlement {
    enum Decision: Equatable { case pending, matched, stableMismatch, unconfirmed }
    static let maximumWait = 0.30
    private(set) var latest: CGRect?
    private var changedAt = 0.0
    private var stableSamples = 0
    let target: CGRect
    private let path: String
    private let terminalMinimum: CGSize?
    private let terminalInterior: TilingTerminalQuantization.RecoveryPlan?
    init(target: CGRect, path: String = "", terminalMinimum: CGSize? = nil, terminalInterior: TilingTerminalQuantization.RecoveryPlan? = nil) {
        self.target = target; self.path = path; self.terminalMinimum = terminalMinimum; self.terminalInterior = terminalInterior
    }

    mutating func observe(_ frame: CGRect?, elapsed: TimeInterval) -> Decision {
        if let frame, Self.matches(frame, target), terminalInterior.map({ $0.acceptsInterior(frame, path: path) }) ?? true { latest = frame; return .matched }
        if let frame, let latest, Self.matches(frame, latest, tolerance: 1) { stableSamples += 1 }
        else { changedAt = elapsed; stableSamples = frame == nil ? 0 : 1 }
        latest = frame
        guard elapsed >= Self.maximumWait else { return .pending }
        return finish(elapsed: elapsed)
    }
    func finish(elapsed: TimeInterval) -> Decision {
        guard stableSamples >= 3 && elapsed - changedAt >= 0.08 else { return .unconfirmed }
        if let terminalInterior { return latest.map { terminalInterior.acceptsInterior($0, path: path) } == true ? .matched : .stableMismatch }
        if let terminalMinimum, let latest,
           TilingTerminalQuantization.fits(latest, requested: target, minimum: terminalMinimum, path: path) { return .matched }
        return .stableMismatch
    }
    private static func matches(_ first: CGRect, _ second: CGRect, tolerance: CGFloat = 4) -> Bool {
        abs(first.minX - second.minX) <= tolerance && abs(first.minY - second.minY) <= tolerance &&
            abs(first.width - second.width) <= tolerance && abs(first.height - second.height) <= tolerance
    }
}

enum TilingShrinkRecovery {
    static func intermediateFrame(before: CGRect, requested: CGRect, actual: CGRect, minimum: CGSize) -> CGRect? {
        guard [before.minX, before.minY, before.width, before.height,
               requested.minX, requested.minY, requested.width, requested.height,
               actual.minX, actual.minY, actual.width, actual.height, minimum.width, minimum.height].allSatisfy(\.isFinite),
              before.width > 0, before.height > 0, actual.width > 0, actual.height > 0,
              minimum.width > 0, minimum.height > 0,
              requested.width >= minimum.width, requested.height >= minimum.height else { return nil }
        func insetAxis(before: CGFloat, requested: CGFloat, actual: CGFloat, minimum: CGFloat) -> CGFloat {
            guard before > requested + 4, abs(actual - before) <= 4 else { return requested }
            let smaller = max(minimum, requested - 64)
            return requested - smaller > 4 ? smaller : requested
        }
        let size = CGSize(width: insetAxis(before: before.width, requested: requested.width, actual: actual.width, minimum: minimum.width),
                          height: insetAxis(before: before.height, requested: requested.height, actual: actual.height, minimum: minimum.height))
        guard size != requested.size else { return nil }
        // Keep the requested top/left edge. Moving only its far edge inward
        // releases a small shrink that macOS kept attached to a display edge.
        return CGRect(origin: requested.origin, size: size)
    }
}

enum TilingPlacementFailure: Equatable {
    case cancelled, minimum(CGSize), unsupported, unconfirmed

    var refusesWindow: Bool {
        switch self {
        case .minimum, .unsupported: return true
        case .cancelled, .unconfirmed: return false
        }
    }
    var retryable: Bool { self == .unconfirmed }

    static func classify(settlement: TilingFrameSettlement.Decision, before: CGRect, requested: CGRect,
                         actual: CGRect?, minimum: CGSize, screenSize: CGSize?, writesAccepted: Bool,
                         permanentFailure: Bool, unavailable: Bool, cancelled: Bool, path: String = "") -> Self {
        guard !cancelled else { return .cancelled }
        if settlement == .stableMismatch, writesAccepted, !unavailable, let actual {
            if TilingTerminalQuantization.bounded(actual, requested: requested, path: path) {
                return permanentFailure ? .unsupported : .unconfirmed
            }
            let constrained = TilingMinimumLearning.constrainedSize(before: before, requested: requested, actual: actual,
                                                                   minimum: minimum, screenSize: screenSize)
            // Stable geometry can still be an unchanged old size or a native
            // transition. Only an observed axis clamp establishes a new limit.
            if TilingMinimumLearning.increased(constrained, from: minimum) { return .minimum(constrained) }
        }
        return permanentFailure ? .unsupported : .unconfirmed
    }
}

// Only a known enabled flag is leased. Even a failed disable message may have
// reached the app, so every attempted lease owes its original value on exit.
struct TilingEnhancedUILeasePolicy {
    let originalValue: Bool?
    private var attempted = false
    private var finished = false
    init(originalValue: Bool?) { self.originalValue = originalValue }
    mutating func suppressionValue() -> Bool? {
        guard !attempted, !finished else { return nil }
        guard originalValue == true else { finished = true; return nil }
        attempted = true
        return false
    }
    mutating func restorationValue() -> Bool? {
        guard attempted, !finished else { return nil }
        finished = true
        return originalValue
    }
}

// AX can wait on an unresponsive application. Keep every automatic-tiling
// message on this serial queue, away from the input tap's main run loop.
// Snapshot handles are immutable and all worker access is serialized.
final class TilingAXWorker: @unchecked Sendable {
    struct ApplicationSnapshot: Sendable { let pid: pid_t; let path: String }
    struct WindowSnapshot: @unchecked Sendable {
        let element: AXUIElement
        let reference: WindowReference
        let path: String
        let frame: CGRect
    }
    struct OriginalSnapshot: @unchecked Sendable {
        let element: AXUIElement
        let reference: WindowReference
        let frame: CGRect // Accessibility coordinates.
        var commandedFrame: CGRect? = nil
    }
    struct PlacementSnapshot: @unchecked Sendable {
        let window: WindowSnapshot
        let frame: CGRect // Accessibility coordinates.
        var screenSize: CGSize? = nil
    }
    struct ScanResult: @unchecked Sendable {
        var windows: [WindowSnapshot] = []
        var minimums: [String: CGSize] = [:]
        var workspaceSpaces: [WindowReference: [UInt64]] = [:]
        var workspaceIncomplete = false
    }
    struct PlaceResult: @unchecked Sendable {
        var revision: UInt64 = 0
        var succeeded = false
        var refused: [WindowReference] = []
        var originals: [OriginalSnapshot] = []
        var minimums: [String: CGSize] = [:]
        var message = "The visible windows changed. Try arranging again."
        var retryable = false
        var placedFrames: [WindowReference: CGRect] = [:] // Verified AX coordinates, including unchanged windows.
        func appKitPlacedFrames(primaryTop: CGFloat) -> [WindowReference: CGRect] {
            guard succeeded else { return [:] }
            return placedFrames.mapValues { CGRect(x: $0.minX, y: primaryTop - $0.maxY, width: $0.width, height: $0.height) }
        }
    }

    private let queue = DispatchQueue(label: "local.deskwisp.tiling-accessibility", qos: .userInitiated)
    private let pointerQueue = DispatchQueue(label: "local.deskwisp.pointer-hit-test", qos: .userInitiated)
    func prepareForManualLayout() async {
        await withCheckedContinuation { continuation in
            queue.async { _ = self.mutations.beginMutation(); continuation.resume() }
        }
    }
    private var mutations = TilingMutationPolicy()

    func scan(applications: [ApplicationSnapshot], primaryTop: CGFloat, screens: [CGRect], verifyingVisibleWorkspace: Bool = false) async -> ScanResult {
        await withCheckedContinuation { continuation in
            queue.async {
                guard AXIsProcessTrusted() else { continuation.resume(returning: ScanResult(workspaceIncomplete: verifyingVisibleWorkspace)); return }
                let visible = Self.visibleReferences()
                var result = ScanResult()
                for app in applications where visible.contains(where: { $0.pid == app.pid }) {
                    let application = AXUIElementCreateApplication(app.pid)
                    AXUIElementSetMessagingTimeout(application, 0.15)
                    var windowList: CFTypeRef?
                    let listStatus = AXUIElementCopyAttributeValue(application, kAXWindowsAttribute as CFString, &windowList)
                    guard listStatus == .success, let windows = windowList as? [AXUIElement] else {
                        if verifyingVisibleWorkspace { result.workspaceIncomplete = true }
                        continue
                    }
                    for window in windows {
                        AXUIElementSetMessagingTimeout(window, 0.15)
                        let observedReference = Self.reference(for: window)
                        // Some apps return additional minimized or off-Space
                        // objects. Only actual on-screen identities can verify
                        // the current desktop; absence says nothing elsewhere.
                        if let observedReference, !visible.contains(observedReference) { continue }
                        let standard = Self.standardWindow(window)
                        switch TilingWorkspaceReadPolicy.windowDecision(reference: observedReference, applicationPID: app.pid, visible: visible, standard: standard) {
                        case .skip: continue
                        case .unreadable:
                            if verifyingVisibleWorkspace { result.workspaceIncomplete = true }
                            continue
                        case .inspect: break
                        }
                        guard let reference = observedReference else { continue }
                        guard (Self.attribute(window, "AXFullScreen") as? Bool) != true,
                              (Self.attribute(window, kAXMinimizedAttribute) as? Bool) != true else { continue }
                        guard let frame = Self.frame(of: window) else {
                            if verifyingVisibleWorkspace { result.workspaceIncomplete = true }
                            continue
                        }
                        guard frame.width > 100, frame.height > 80 else { continue }
                        var resizable = DarwinBoolean(false), movable = DarwinBoolean(false)
                        let sizeStatus = AXUIElementIsAttributeSettable(window, kAXSizeAttribute as CFString, &resizable)
                        let positionStatus = AXUIElementIsAttributeSettable(window, kAXPositionAttribute as CFString, &movable)
                        if verifyingVisibleWorkspace && [sizeStatus, positionStatus].contains(where: { $0 == .cannotComplete || $0 == .invalidUIElement }) { result.workspaceIncomplete = true }
                        guard sizeStatus == .success, positionStatus == .success,
                              resizable.boolValue, movable.boolValue else { continue }
                        let cocoaFrame = Self.flip(frame, primaryTop: primaryTop)
                        guard screens.contains(where: { $0.intersects(cocoaFrame) }) else { continue }
                        result.windows.append(WindowSnapshot(element: window, reference: reference, path: app.path, frame: cocoaFrame))
                        if verifyingVisibleWorkspace {
                            let spaces = SLSCopySpacesForWindows(cid, 0x7, [NSNumber(value: reference.id)] as CFArray).takeRetainedValue() as? [NSNumber] ?? []
                            result.workspaceSpaces[reference] = spaces.map(\.uint64Value)
                        }
                        let minimum = Self.minimumSize(of: window, learned: result.minimums[app.path])
                        result.minimums[app.path] = minimum
                    }
                }
                if verifyingVisibleWorkspace {
                    let after = Self.visibleReferences()
                    result.workspaceIncomplete = !TilingWorkspaceReadPolicy.isComplete(before: visible, after: after,
                        applicationPIDs: Set(applications.map(\.pid)), unreadable: result.workspaceIncomplete)
                    for window in result.windows {
                        let expected = Self.flip(window.frame, primaryTop: primaryTop)
                        guard Self.reference(for: window.element) == window.reference,
                              let actual = Self.frame(of: window.element), TilingMutationPolicy.frameIsUnchanged(actual, lastCommanded: expected) else {
                            result.workspaceIncomplete = true; break
                        }
                    }
                }
                continuation.resume(returning: result)
            }
        }
    }

    func place(_ placements: [PlacementSnapshot], learned: [String: CGSize], screenSizes: [CGSize], token: TilingCancellationToken) async -> PlaceResult {
        await withCheckedContinuation { continuation in
            queue.async {
                let revision = self.mutations.beginMutation()
                var result = Self.performPlacement(placements, learned: learned, screenSizes: screenSizes, token: token)
                result.revision = revision
                continuation.resume(returning: result)
            }
        }
    }

    func restore(_ originals: [OriginalSnapshot]) async -> Bool {
        await withCheckedContinuation { continuation in
            queue.async { _ = self.mutations.beginMutation(); continuation.resume(returning: Self.rollback(originals)) }
        }
    }

    func rollbackCancelled(_ result: PlaceResult) async {
        await withCheckedContinuation { continuation in
            queue.async {
                if self.mutations.mayRollback(result.revision) {
                    _ = self.mutations.beginMutation()
                    _ = Self.rollback(result.originals, preservingManualChanges: true)
                }
                continuation.resume()
            }
        }
    }

    func frame(of window: WindowSnapshot, primaryTop: CGFloat) async -> CGRect? {
        await withCheckedContinuation { continuation in
            queue.async {
                AXUIElementSetMessagingTimeout(window.element, 0.15)
                guard Self.visibleReferences().contains(window.reference), Self.reference(for: window.element) == window.reference else {
                    continuation.resume(returning: nil); return
                }
                continuation.resume(returning: Self.frame(of: window.element).map { Self.flip($0, primaryTop: primaryTop) })
            }
        }
    }

    func focusedReference(pid: pid_t) async -> WindowReference? {
        await withCheckedContinuation { continuation in
            queue.async {
                let application = AXUIElementCreateApplication(pid)
                AXUIElementSetMessagingTimeout(application, 0.15)
                guard let value = Self.attribute(application, kAXFocusedWindowAttribute), CFGetTypeID(value) == AXUIElementGetTypeID() else {
                    continuation.resume(returning: nil); return
                }
                let window = value as! AXUIElement
                AXUIElementSetMessagingTimeout(window, 0.15)
                guard Self.standardWindow(window) == true else { continuation.resume(returning: nil); return }
                let reference = Self.reference(for: window)
                continuation.resume(returning: reference.flatMap { Self.visibleReferences().contains($0) ? $0 : nil })
            }
        }
    }

    func topmostReference(at point: CGPoint, ownPID: pid_t) async -> WindowReference? {
        await withCheckedContinuation { continuation in
            pointerQueue.async {
                let info = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
                let top = info.first { item in
                    guard let pid = item[kCGWindowOwnerPID as String] as? NSNumber,
                          pid.int32Value != ownPID,
                          (item[kCGWindowAlpha as String] as? NSNumber)?.doubleValue != 0,
                          let bounds = item[kCGWindowBounds as String] as? [String: Any],
                          let frame = CGRect(dictionaryRepresentation: bounds as CFDictionary) else { return false }
                    return frame.contains(point)
                }
                guard let top, let id = top[kCGWindowNumber as String] as? NSNumber,
                      let pid = top[kCGWindowOwnerPID as String] as? NSNumber else { continuation.resume(returning: nil); return }
                continuation.resume(returning: WindowReference(id: id.uint32Value, pid: pid.int32Value))
            }
        }
    }

    func raise(_ window: WindowSnapshot, activate: Bool, token: TilingCancellationToken?) async {
        await withCheckedContinuation { continuation in
            queue.async {
                AXUIElementSetMessagingTimeout(window.element, 0.15)
                guard token?.isCancelled != true, Self.visibleReferences().contains(window.reference), Self.reference(for: window.element) == window.reference else {
                    continuation.resume(); return
                }
                _ = AXUIElementPerformAction(window.element, kAXRaiseAction as CFString)
                let application = AXUIElementCreateApplication(window.reference.pid)
                AXUIElementSetMessagingTimeout(application, 0.15)
                if activate, token?.isCancelled != true, Self.visibleReferences().contains(window.reference) {
                    _ = AXUIElementSetAttributeValue(application, kAXFocusedWindowAttribute as CFString, window.element)
                }
                continuation.resume()
            }
        }
    }

    func close(_ window: WindowSnapshot, token: TilingCancellationToken?) async -> Bool {
        await withCheckedContinuation { continuation in
            queue.async {
                AXUIElementSetMessagingTimeout(window.element, 0.15)
                guard token?.isCancelled != true, Self.visibleReferences().contains(window.reference),
                      Self.reference(for: window.element) == window.reference,
                      let value = Self.attribute(window.element, kAXCloseButtonAttribute), CFGetTypeID(value) == AXUIElementGetTypeID() else {
                    continuation.resume(returning: false); return
                }
                let button = value as! AXUIElement
                AXUIElementSetMessagingTimeout(button, 0.15)
                guard token?.isCancelled != true, Self.visibleReferences().contains(window.reference),
                      Self.reference(for: window.element) == window.reference else {
                    continuation.resume(returning: false); return
                }
                _ = self.mutations.beginMutation()
                // Press the native close control so the app handles unsaved
                // work and its normal Save/Cancel dialog itself.
                continuation.resume(returning: AXUIElementPerformAction(button, kAXPressAction as CFString) == .success)
            }
        }
    }

    private static func performPlacement(_ placements: [PlacementSnapshot], learned: [String: CGSize], screenSizes: [CGSize], token: TilingCancellationToken) -> PlaceResult {
        var result = PlaceResult()
        guard !token.isCancelled else { result.message = "Arranging cancelled. Your windows stay in place."; return result }
        guard AXIsProcessTrusted() else { result.message = "Enable Device Control access before arranging windows."; return result }
        guard !placements.isEmpty else { result.succeeded = true; result.message = "No windows to arrange."; return result }
        let visible = visibleReferences()
        guard Set(placements.map { $0.window.reference }).count == placements.count,
              placements.allSatisfy({ valid($0.frame) }) else { return result }
        guard placements.allSatisfy({ visible.contains($0.window.reference) }) else { result.retryable = true; return result }
        var before: [OriginalSnapshot] = []
        for placement in placements {
            guard !token.isCancelled else { result.message = "Arranging cancelled. Your windows stay in place."; return result }
            AXUIElementSetMessagingTimeout(placement.window.element, 0.15)
            guard reference(for: placement.window.element) == placement.window.reference,
                  (attribute(placement.window.element, "AXFullScreen") as? Bool) != true,
                  (attribute(placement.window.element, kAXMinimizedAttribute) as? Bool) != true,
                  let oldFrame = frame(of: placement.window.element) else {
                result.retryable = true
                result.message = "\(appName(placement.window.path)) did not provide an adjustable visible window in time. No windows were moved. Retile can retry."
                return result
            }
            let minimum = minimumSize(of: placement.window.element, learned: learned[placement.window.path])
            result.minimums[placement.window.path] = minimum
            if placement.frame.width + 4 < minimum.width || placement.frame.height + 4 < minimum.height { result.refused.append(placement.window.reference) }
            before.append(OriginalSnapshot(element: placement.window.element, reference: placement.window.reference, frame: oldFrame))
        }
        guard result.refused.isEmpty else {
            let names = placements.filter { result.refused.contains($0.window.reference) }.map { appName($0.window.path) }
            result.message = "\(Array(Set(names)).sorted().joined(separator: ", ")) needs more room than its tile and will stay floating. No windows were moved."
            return result
        }
        // Recheck every identity's desktop after preflight, before writing any.
        guard !token.isCancelled, Set(placements.map { $0.window.reference }).isSubset(of: visibleReferences()) else {
            result.message = token.isCancelled ? "Arranging cancelled. Your windows stay in place." : "The visible desktop changed. No windows were moved."
            result.retryable = !token.isCancelled
            return result
        }
        // Enhanced UI can animate cross-process geometry changes and expose
        // intermediate frames. Lease the app flag only around this explicit
        // transaction, including settling and any rollback, then restore it.
        let changingPIDs = placements.indices.filter { !nearlyEqual(before[$0].frame, placements[$0].frame) }.map { placements[$0].window.reference.pid }
        var enhancedUI = leaseEnhancedUI(for: changingPIDs, token: token)
        defer { restoreEnhancedUI(&enhancedUI) }
        var attempted: [OriginalSnapshot] = []
        for (index, placement) in placements.enumerated() {
            if nearlyEqual(before[index].frame, placement.frame) {
                result.placedFrames[placement.window.reference] = before[index].frame
                continue
            }
            let minimum = result.minimums[placement.window.path] ?? CGSize(width: 100, height: 80)
            attempted.append(before[index])
            var write = set(placement.window.element, reference: placement.window.reference, frame: placement.frame, token: token)
            attempted[attempted.count - 1].commandedFrame = write.commandedFrame
            var settlement = settle(placement.window, target: placement.frame, token: token, terminalMinimum: write.permitsTerminalQuantization ? minimum : nil)
            var recoveryDiagnostic = ""
            var recoveryAttempted = false
            var recoveryUnconfirmed = false
            var recoveryOwnershipLost = false
            var classificationBefore = before[index].frame
            var terminalMismatch = false
            if settlement.decision != .matched, write.finalSize == .success,
               let actual = settlement.actual, !token.isCancelled,
               abs(actual.width - placement.frame.width) <= 4, abs(actual.height - placement.frame.height) <= 4 {
                // An accepted resize can release an edge restriction from the
                // old size. Correct position once with the size now verified.
                write.positionRepair = repairPosition(placement.window, target: placement.frame, expected: actual, token: token)
                if write.positionRepair == .success { attempted[attempted.count - 1].commandedFrame = placement.frame }
                if write.positionRepair != nil { settlement = settle(placement.window, target: placement.frame, token: token, terminalMinimum: write.permitsTerminalQuantization ? minimum : nil) }
            }
            if settlement.decision == .stableMismatch, write.accepted, !write.hasPermanentFailure, !settlement.unavailable, !token.isCancelled,
               let actual = settlement.actual, TilingTerminalQuantization.bounded(actual, requested: placement.frame, path: placement.window.path) {
                terminalMismatch = true
                if let plan = TilingTerminalQuantization.recoveryPlan(actual: actual, requested: placement.frame, minimum: minimum, path: placement.window.path) {
                    recoveryAttempted = true
                    let repair = recoverTerminalCells(placement.window, plan: plan, token: token)
                    write.terminalSizeRepair = repair.sizeStatus
                    if let commanded = repair.commandedFrame { attempted[attempted.count - 1].commandedFrame = commanded }
                    settlement = repair.settlement
                    recoveryOwnershipLost = repair.ownershipLost
                    recoveryDiagnostic = repair.diagnostic
                }
            }
            let initialFailure = TilingPlacementFailure.classify(settlement: settlement.decision, before: before[index].frame,
                requested: placement.frame, actual: settlement.actual,
                minimum: result.minimums[placement.window.path] ?? CGSize(width: 100, height: 80), screenSize: placement.screenSize,
                writesAccepted: write.accepted, permanentFailure: write.hasPermanentFailure,
                unavailable: settlement.unavailable, cancelled: token.isCancelled, path: placement.window.path)
            if !terminalMismatch, initialFailure == .unconfirmed, settlement.decision == .stableMismatch, write.accepted, !settlement.unavailable, !token.isCancelled,
               let actual = settlement.actual,
               let intermediate = TilingShrinkRecovery.intermediateFrame(before: before[index].frame, requested: placement.frame,
                    actual: actual, minimum: result.minimums[placement.window.path] ?? CGSize(width: 100, height: 80)) {
                // One bounded inward shrink followed by the exact target can
                // release a sticky far edge. Intermediate reads never learn a
                // minimum, and every write retains its cancellation ownership.
                recoveryAttempted = true
                let intermediateWrite = set(placement.window.element, reference: placement.window.reference, frame: intermediate, token: token, expectedFrame: actual)
                if let commanded = intermediateWrite.commandedFrame { attempted[attempted.count - 1].commandedFrame = commanded }
                let intermediateSettlement = settle(placement.window, target: intermediate, token: token, terminalMinimum: intermediateWrite.permitsTerminalQuantization ? minimum : nil)
                if intermediateSettlement.decision == .matched, let verified = intermediateSettlement.actual { attempted[attempted.count - 1].commandedFrame = verified }
                recoveryDiagnostic = " Shrink recovery requested \(frameDescription(intermediate)); observed \(intermediateSettlement.actual.map(frameDescription) ?? "unavailable"). AX \(intermediateWrite.statusDescription)."
                if intermediateSettlement.decision == .matched, let verified = intermediateSettlement.actual, !token.isCancelled {
                    classificationBefore = verified
                    write = set(placement.window.element, reference: placement.window.reference, frame: placement.frame, token: token, expectedFrame: verified)
                    if let commanded = write.commandedFrame { attempted[attempted.count - 1].commandedFrame = commanded }
                    settlement = settle(placement.window, target: placement.frame, token: token, terminalMinimum: write.permitsTerminalQuantization ? minimum : nil)
                    recoveryOwnershipLost = write.ownershipLost && settlement.decision != .matched
                } else {
                    recoveryUnconfirmed = true
                    recoveryOwnershipLost = intermediateWrite.ownershipLost
                    settlement = SettlementResult(decision: .unconfirmed, actual: intermediateSettlement.actual, unavailable: intermediateSettlement.unavailable)
                }
            }
            if settlement.decision == .matched, let verified = settlement.actual { attempted[attempted.count - 1].commandedFrame = verified }
            guard settlement.decision == .matched, let verified = settlement.actual, !token.isCancelled else {
                let failure: TilingPlacementFailure = recoveryOwnershipLost ? .cancelled : TilingPlacementFailure.classify(settlement: terminalMismatch ? .unconfirmed : settlement.decision, before: classificationBefore,
                    requested: placement.frame, actual: settlement.actual,
                    minimum: result.minimums[placement.window.path] ?? CGSize(width: 100, height: 80), screenSize: placement.screenSize,
                    writesAccepted: write.accepted, permanentFailure: !recoveryUnconfirmed && write.hasPermanentFailure,
                    unavailable: settlement.unavailable, cancelled: token.isCancelled, path: placement.window.path)
                if !token.isCancelled, case .minimum(let minimum) = failure {
                    result.minimums[placement.window.path] = minimum
                }
                if !token.isCancelled, failure.refusesWindow { result.refused = [placement.window.reference] }
                let restored = rollback(attempted, preservingManualChanges: token.isCancelled || recoveryAttempted)
                result.retryable = !token.isCancelled && failure.retryable && (!recoveryAttempted || restored)
                if token.isCancelled { result.message = "Arranging cancelled. Previous positions were restored where visible." }
                else if recoveryOwnershipLost { result.message = "\(appName(placement.window.path)) changed during shrink recovery. Its current position was preserved.\(recoveryDiagnostic)" }
                else {
                    let reason: String
                    switch failure {
                    case .minimum: reason = "reached a confirmed minimum size"
                    case .unsupported: reason = "does not support this adjustment"
                    case .cancelled, .unconfirmed: reason = "did not confirm the adjustment in time"
                    }
                    let actual = settlement.actual.map(frameDescription) ?? "unavailable"
                    let enhancedState = enhancedUI.first { $0.pid == placement.window.reference.pid }?.diagnostic ?? "not read"
                    result.message = "\(appName(placement.window.path)) \(reason). Requested \(frameDescription(placement.frame)); observed \(actual). AX \(write.statusDescription). Enhanced UI \(enhancedState).\(recoveryDiagnostic) Previous positions were restored where visible." + (result.refused.isEmpty ? " Retile can retry." : " This window will stay floating.")
                }
                return result
            }
            // Geometry is authoritative even if a short AX message timeout
            // reported failure after the app had already accepted the change.
            attempted[attempted.count - 1].commandedFrame = verified
            result.placedFrames[placement.window.reference] = verified
        }
        guard !token.isCancelled else {
            _ = rollback(attempted, preservingManualChanges: true)
            result.message = "Arranging cancelled. Previous positions were restored where visible."
            return result
        }
        result.succeeded = true
        result.originals = attempted
        result.message = attempted.isEmpty ? "Windows already match the layout." : "\(attempted.count) windows arranged. Undo is available."
        return result
    }

    private static func attribute(_ element: AXUIElement, _ key: String) -> CFTypeRef? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, key as CFString, &value) == .success ? value : nil
    }
    private static func standardWindow(_ element: AXUIElement) -> Bool? {
        TilingWindowEventPolicy.standardWindow(role: attribute(element, kAXRoleAttribute) as? String,
                                               subrole: attribute(element, kAXSubroleAttribute) as? String)
    }
    private static func reference(for element: AXUIElement) -> WindowReference? {
        var pid: pid_t = 0, id: CGWindowID = 0
        guard AXUIElementGetPid(element, &pid) == .success, windowIDForAX(element, &id) == .success else { return nil }
        return WindowReference(id: id, pid: pid)
    }
    private static func frame(of element: AXUIElement) -> CGRect? {
        guard let position = attribute(element, kAXPositionAttribute), let dimensions = attribute(element, kAXSizeAttribute),
              CFGetTypeID(position) == AXValueGetTypeID(), CFGetTypeID(dimensions) == AXValueGetTypeID() else { return nil }
        var point = CGPoint.zero, size = CGSize.zero
        guard AXValueGetValue(position as! AXValue, .cgPoint, &point), AXValueGetValue(dimensions as! AXValue, .cgSize, &size) else { return nil }
        let frame = CGRect(origin: point, size: size)
        return valid(frame) ? frame : nil
    }
    private static func minimumSize(of element: AXUIElement, learned: CGSize?) -> CGSize {
        var result = learned ?? CGSize(width: 100, height: 80)
        if let value = attribute(element, "AXMinSize"), CFGetTypeID(value) == AXValueGetTypeID() {
            var size = CGSize.zero
            if AXValueGetValue(value as! AXValue, .cgSize, &size), size.width.isFinite, size.height.isFinite, size.width > 0, size.height > 0 {
                result.width = max(result.width, size.width); result.height = max(result.height, size.height)
            }
        }
        return result
    }
    private struct EnhancedUILease {
        let pid: pid_t
        let application: AXUIElement
        var policy: TilingEnhancedUILeasePolicy
        var disableStatus: AXError?
        var diagnostic: String {
            guard let original = policy.originalValue else { return "unavailable" }
            guard original else { return "off" }
            return disableStatus == .success ? "on; temporarily suppressed" : "on; suppression error \(disableStatus?.rawValue ?? 0)"
        }
    }
    private static let enhancedUIAttribute = "AXEnhancedUserInterface"
    private static func enhancedUIValue(_ application: AXUIElement) -> Bool? {
        guard let value = attribute(application, enhancedUIAttribute), CFGetTypeID(value) == CFBooleanGetTypeID() else { return nil }
        return CFBooleanGetValue((value as! CFBoolean))
    }
    private static func leaseEnhancedUI(for pids: [pid_t], token: TilingCancellationToken? = nil) -> [EnhancedUILease] {
        var leases: [EnhancedUILease] = []
        for pid in Set(pids).sorted() {
            guard token?.isCancelled != true else { break }
            let application = AXUIElementCreateApplication(pid)
            AXUIElementSetMessagingTimeout(application, 0.15)
            var policy = TilingEnhancedUILeasePolicy(originalValue: enhancedUIValue(application))
            var disabled: AXError?
            if policy.suppressionValue() != nil {
                disabled = AXUIElementSetAttributeValue(application, enhancedUIAttribute as CFString, kCFBooleanFalse)
            }
            leases.append(EnhancedUILease(pid: pid, application: application, policy: policy, disableStatus: disabled))
        }
        return leases
    }
    private static func restoreEnhancedUI(_ leases: inout [EnhancedUILease]) {
        for index in leases.indices {
            guard let original = leases[index].policy.restorationValue() else { continue }
            let application = leases[index].application
            let value = original ? kCFBooleanTrue! : kCFBooleanFalse!
            _ = AXUIElementSetAttributeValue(application, enhancedUIAttribute as CFString, value)
            if enhancedUIValue(application) != original {
                // A timed-out message may still arrive. One bounded repeat
                // restores this same original value without persisting a mode.
                _ = AXUIElementSetAttributeValue(application, enhancedUIAttribute as CFString, value)
            }
        }
    }
    private struct WriteResult {
        var initialSize: AXError?
        var position: AXError?
        var finalSize: AXError?
        var positionRepair: AXError?
        var terminalSizeRepair: AXError?
        var commandedFrame: CGRect?
        var ownershipLost = false
        var accepted: Bool { (position == .success || positionRepair == .success) && finalSize == .success && (terminalSizeRepair == nil || terminalSizeRepair == .success) }
        var permitsTerminalQuantization: Bool { !hasPermanentFailure && (terminalSizeRepair == nil || terminalSizeRepair == .success) && [initialSize, finalSize, terminalSizeRepair].contains { $0 == .success } }
        var hasPermanentFailure: Bool {
            // A rejected optional cell request does not establish that the
            // original, already accepted tile adjustment is unsupported.
            [initialSize, position, finalSize, positionRepair].contains { error in
                guard let error else { return false }
                return [.attributeUnsupported, .notImplemented, .illegalArgument].contains(error)
            }
        }
        var statusDescription: String {
            "size \(describe(initialSize)), move \(describe(position)), resize \(describe(finalSize))" + (positionRepair.map { ", corrective move \(describe($0))" } ?? "") + (terminalSizeRepair.map { ", cell resize \(describe($0))" } ?? "")
        }
        private func describe(_ error: AXError?) -> String {
            guard let error else { return "not sent" }
            switch error {
            case .success: return "OK"
            case .cannotComplete: return "messaging failed (\(error.rawValue))"
            case .attributeUnsupported: return "unsupported (\(error.rawValue))"
            case .invalidUIElement: return "window unavailable (\(error.rawValue))"
            case .illegalArgument: return "rejected value (\(error.rawValue))"
            case .apiDisabled: return "access unavailable (\(error.rawValue))"
            default: return "error \(error.rawValue)"
            }
        }
    }
    private static func set(_ element: AXUIElement, reference: WindowReference, frame: CGRect, token: TilingCancellationToken?, expectedFrame: CGRect? = nil) -> WriteResult {
        var expected = expectedFrame
        var result = WriteResult()
        func canWrite() -> Bool {
            guard token?.isCancelled != true, self.reference(for: element) == reference, visibleReferences().contains(reference) else { return false }
            if let expected, self.frame(of: element).map({ TilingMutationPolicy.frameIsUnchanged($0, lastCommanded: expected) }) != true {
                result.ownershipLost = true
                return false
            }
            return true
        }
        guard valid(frame), canWrite(), var commanded = self.frame(of: element) else { return result }
        var point = frame.origin, size = frame.size
        guard let position = AXValueCreate(.cgPoint, &point), let dimensions = AXValueCreate(.cgSize, &size) else { return result }
        let initialSize = AXUIElementSetAttributeValue(element, kAXSizeAttribute as CFString, dimensions)
        result.initialSize = initialSize
        if initialSize == .success {
            commanded.size = frame.size; result.commandedFrame = commanded
            if expected != nil { expected = commanded }
        }
        guard canWrite() else { return result }
        let moved = AXUIElementSetAttributeValue(element, kAXPositionAttribute as CFString, position)
        result.position = moved
        if moved == .success {
            commanded.origin = frame.origin; result.commandedFrame = commanded
            if expected != nil { expected = commanded }
        }
        guard canWrite() else { return result }
        let sized = AXUIElementSetAttributeValue(element, kAXSizeAttribute as CFString, dimensions)
        result.finalSize = sized
        if sized == .success { commanded.size = frame.size; result.commandedFrame = commanded }
        return result
    }
    private static func repairPosition(_ window: WindowSnapshot, target: CGRect, expected: CGRect, token: TilingCancellationToken) -> AXError? {
        guard !token.isCancelled, visibleReferences().contains(window.reference), reference(for: window.element) == window.reference,
              let current = frame(of: window.element), nearlyEqual(current, expected),
              abs(current.width - target.width) <= 4, abs(current.height - target.height) <= 4,
              !nearlyEqual(current, target) else { return nil }
        var point = target.origin
        guard let position = AXValueCreate(.cgPoint, &point), !token.isCancelled else { return nil }
        return AXUIElementSetAttributeValue(window.element, kAXPositionAttribute as CFString, position)
    }
    private struct SizeRepairResult {
        var status: AXError?
        var commandedFrame: CGRect?
        var ownershipLost = false
    }
    private static func repairTerminalSize(_ window: WindowSnapshot, target: CGRect, expected: CGRect, token: TilingCancellationToken) -> SizeRepairResult {
        var result = SizeRepairResult()
        guard TilingTerminalQuantization.isTerminal(window.path), !token.isCancelled, valid(target),
              visibleReferences().contains(window.reference), reference(for: window.element) == window.reference,
              let current = frame(of: window.element) else { return result }
        guard TilingMutationPolicy.frameIsUnchanged(current, lastCommanded: expected) else { result.ownershipLost = true; return result }
        var size = target.size
        guard let dimensions = AXValueCreate(.cgSize, &size), !token.isCancelled else { return result }
        result.status = AXUIElementSetAttributeValue(window.element, kAXSizeAttribute as CFString, dimensions)
        if result.status == .success { result.commandedFrame = CGRect(origin: current.origin, size: size) }
        return result
    }
    private struct TerminalRecoveryResult {
        var settlement: SettlementResult
        var sizeStatus: AXError?
        var commandedFrame: CGRect?
        var ownershipLost = false
        var diagnostic = ""
    }
    private static func recoverTerminalCells(_ window: WindowSnapshot, plan: TilingTerminalQuantization.RecoveryPlan, token: TilingCancellationToken) -> TerminalRecoveryResult {
        var result = TerminalRecoveryResult(settlement: SettlementResult(decision: .unconfirmed, actual: plan.initialActual))
        var expected = plan.initialActual
        if let interior = plan.interior {
            // Detach the far edge before selecting a final whole text cell.
            // Only axes being repaired need verified inward progress.
            let repair = repairTerminalSize(window, target: interior, expected: expected, token: token)
            result.sizeStatus = repair.status
            if let commanded = repair.commandedFrame { result.commandedFrame = commanded }
            let inward = settle(window, target: interior, token: token, terminalInterior: plan)
            if repair.status == .success, !repair.ownershipLost, inward.decision == .matched, let verified = inward.actual { result.commandedFrame = verified }
            result.diagnostic = " Terminal interior requested \(frameDescription(interior)); observed \(inward.actual.map(frameDescription) ?? "unavailable")."
            guard repair.status == .success, !repair.ownershipLost, inward.decision == .matched, let verified = inward.actual, !token.isCancelled else {
                result.settlement = SettlementResult(decision: .unconfirmed, actual: inward.actual, unavailable: inward.unavailable)
                result.ownershipLost = repair.ownershipLost
                return result
            }
            expected = verified
        }
        let repair = repairTerminalSize(window, target: plan.finalRequest, expected: expected, token: token)
        result.sizeStatus = repair.status
        if let commanded = repair.commandedFrame { result.commandedFrame = commanded }
        let final = settle(window, target: plan.originalTile, token: token, terminalMinimum: repair.status == .success ? plan.minimum : nil)
        if !repair.ownershipLost, final.decision == .matched, let verified = final.actual { result.commandedFrame = verified }
        result.ownershipLost = repair.ownershipLost
        result.settlement = repair.ownershipLost ? SettlementResult(decision: .unconfirmed, actual: final.actual, unavailable: final.unavailable) : final
        result.diagnostic += " Terminal cell request \(frameDescription(plan.finalRequest)); observed \(final.actual.map(frameDescription) ?? "unavailable")."
        return result
    }
    private struct SettlementResult {
        var decision: TilingFrameSettlement.Decision
        var actual: CGRect?
        var unavailable = false
    }
    private static func settle(_ window: WindowSnapshot, target: CGRect, token: TilingCancellationToken?, terminalMinimum: CGSize? = nil, terminalInterior: TilingTerminalQuantization.RecoveryPlan? = nil) -> SettlementResult {
        let started = ProcessInfo.processInfo.systemUptime
        var settlement = TilingFrameSettlement(target: target, path: window.path, terminalMinimum: terminalMinimum, terminalInterior: terminalInterior)
        defer { AXUIElementSetMessagingTimeout(window.element, 0.15) }
        while true {
            let remaining = TilingFrameSettlement.maximumWait - (ProcessInfo.processInfo.systemUptime - started)
            guard remaining > 0 else {
                return SettlementResult(decision: settlement.finish(elapsed: TilingFrameSettlement.maximumWait), actual: settlement.latest)
            }
            // Reserve time for the identity, position and size messages within
            // this deadline rather than adding three full timeouts at its end.
            AXUIElementSetMessagingTimeout(window.element, Float(min(0.15, max(0.005, remaining / 3))))
            guard token?.isCancelled != true, visibleReferences().contains(window.reference), reference(for: window.element) == window.reference else {
                return SettlementResult(decision: .unconfirmed, actual: settlement.latest, unavailable: true)
            }
            let actual = frame(of: window.element)
            let elapsed = ProcessInfo.processInfo.systemUptime - started
            let decision = settlement.observe(actual, elapsed: elapsed)
            if decision != .pending { return SettlementResult(decision: decision, actual: settlement.latest) }
            Thread.sleep(forTimeInterval: min(0.02, max(0, TilingFrameSettlement.maximumWait - elapsed)))
        }
    }
    private static func appName(_ path: String) -> String { URL(fileURLWithPath: path).deletingPathExtension().lastPathComponent }
    private static func frameDescription(_ frame: CGRect) -> String {
        "\(Int(frame.width.rounded())) × \(Int(frame.height.rounded())) pt at \(Int(frame.minX.rounded())), \(Int(frame.minY.rounded()))"
    }
    private static func rollback(_ originals: [OriginalSnapshot], preservingManualChanges: Bool = false) -> Bool {
        let visible = visibleReferences()
        let restoringPIDs = originals.filter { visible.contains($0.reference) && intersectsConnectedDisplay($0.frame) }.map { $0.reference.pid }
        var enhancedUI = leaseEnhancedUI(for: restoringPIDs)
        defer { restoreEnhancedUI(&enhancedUI) }
        var restored = true
        for original in originals {
            AXUIElementSetMessagingTimeout(original.element, 0.15)
            guard visibleReferences().contains(original.reference), reference(for: original.element) == original.reference,
                  intersectsConnectedDisplay(original.frame) else { restored = false; continue }
            if preservingManualChanges, original.commandedFrame == nil { continue }
            let write = set(original.element, reference: original.reference, frame: original.frame, token: nil,
                            expectedFrame: preservingManualChanges ? original.commandedFrame : nil)
            if preservingManualChanges && write.commandedFrame == nil { restored = false; continue }
            let snapshot = WindowSnapshot(element: original.element, reference: original.reference, path: "", frame: original.frame)
            if settle(snapshot, target: original.frame, token: nil).decision != .matched { restored = false }
        }
        return restored
    }
    private static func valid(_ frame: CGRect) -> Bool {
        frame.minX.isFinite && frame.minY.isFinite && frame.width.isFinite && frame.height.isFinite && frame.width > 0 && frame.height > 0
    }
    private static func intersectsConnectedDisplay(_ frame: CGRect) -> Bool {
        var displays = [CGDirectDisplayID](repeating: 0, count: 32)
        var count: UInt32 = 0
        guard CGGetActiveDisplayList(UInt32(displays.count), &displays, &count) == .success else { return false }
        return displays.prefix(Int(count)).contains { display in
            let intersection = frame.intersection(CGDisplayBounds(display))
            return !intersection.isNull && intersection.width > 100 && intersection.height > 80
        }
    }
    private static func nearlyEqual(_ first: CGRect, _ second: CGRect) -> Bool {
        abs(first.minX - second.minX) <= 4 && abs(first.minY - second.minY) <= 4 && abs(first.width - second.width) <= 4 && abs(first.height - second.height) <= 4
    }
    private static func flip(_ frame: CGRect, primaryTop: CGFloat) -> CGRect {
        CGRect(x: frame.minX, y: primaryTop - frame.maxY, width: frame.width, height: frame.height)
    }
    private static func visibleReferences() -> Set<WindowReference> {
        let info = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        return Set(info.compactMap { item in
            guard (item[kCGWindowLayer as String] as? Int) == 0,
                  let number = item[kCGWindowNumber as String] as? NSNumber,
                  let pid = item[kCGWindowOwnerPID as String] as? NSNumber,
                  let bounds = item[kCGWindowBounds as String] as? [String: Any],
                  let frame = CGRect(dictionaryRepresentation: bounds as CFDictionary), frame.width > 0, frame.height > 0 else { return nil }
            return WindowReference(id: number.uint32Value, pid: pid.int32Value)
        })
    }
}

extension WindowArranger {
    func prepareForManualLayout() async { await tilingWorker.prepareForManualLayout() }
    func scanForTiling() async -> [Window] {
        let ownPID = ProcessInfo.processInfo.processIdentifier
        let apps = NSWorkspace.shared.runningApplications.compactMap { app -> TilingAXWorker.ApplicationSnapshot? in
            guard app.activationPolicy == .regular, !app.isHidden, app.processIdentifier != ownPID, let path = app.bundleURL?.path else { return nil }
            return .init(pid: app.processIdentifier, path: path)
        }
        let result = await tilingWorker.scan(applications: apps, primaryTop: NSScreen.screens.first?.frame.maxY ?? 0, screens: NSScreen.screens.map(\.frame))
        mergeTilingMinimums(result.minimums)
        return result.windows.map { Window(element: $0.element, id: $0.reference.id, pid: $0.reference.pid, path: $0.path, frame: $0.frame) }
    }
    func placeForTiling(_ placements: [Placement], captureUndo: Bool = true, token: TilingCancellationToken) async -> PlacementResult {
        let top = NSScreen.screens.first?.frame.maxY ?? 0
        let screens = NSScreen.screens
        let snapshot = placements.map { placement in
            let screen = screens.first { LayoutDetection.belongs(placement.frame, to: $0.frame, allScreens: screens.map(\.frame)) }
            return TilingAXWorker.PlacementSnapshot(window: tilingSnapshot(placement.window), frame: CGRect(x: placement.frame.minX, y: top - placement.frame.maxY, width: placement.frame.width, height: placement.frame.height), screenSize: screen?.visibleFrame.size)
        }
        let result = await tilingWorker.place(snapshot, learned: learnedMinimums, screenSizes: NSScreen.screens.map { $0.visibleFrame.size }, token: token)
        mergeTilingMinimums(result.minimums)
        if result.succeeded && token.isCancelled {
            await tilingWorker.rollbackCancelled(result)
            return .init(succeeded: false, message: "Arranging cancelled. Previous positions were restored where visible.")
        }
        if result.succeeded && captureUndo {
            let moved = result.originals.filter { old in result.placedFrames[old.reference].map { !Self.nearlyEqual($0, old.frame) } ?? true }
            tilingHistory.record(Dictionary(moved.map { ($0.reference, Original(window: $0.element, reference: $0.reference, frame: $0.frame)) }, uniquingKeysWith: { first, _ in first }),
                                 baseline: undoBaseline, at: ProcessInfo.processInfo.systemUptime)
        }
        return .init(succeeded: result.succeeded, refused: result.refused, message: result.message, retryable: result.retryable, placedFrames: result.appKitPlacedFrames(primaryTop: top))
    }
    func restoreForTiling(_ step: TilingUndoHistory<Original>.Step) async -> Bool {
        await tilingWorker.restore(step.items.values.map { .init(element: $0.window, reference: $0.reference, frame: $0.frame) })
    }
    func frameForTiling(_ window: Window) async -> CGRect? {
        await tilingWorker.frame(of: tilingSnapshot(window), primaryTop: NSScreen.screens.first?.frame.maxY ?? 0)
    }
    func focusedReferenceForTiling() async -> WindowReference? {
        guard let app = NSWorkspace.shared.frontmostApplication, app.processIdentifier != ProcessInfo.processInfo.processIdentifier else { return nil }
        return await tilingWorker.focusedReference(pid: app.processIdentifier)
    }
    func topmostReferenceForTiling(at point: CGPoint) async -> WindowReference? {
        let top = NSScreen.screens.first?.frame.maxY ?? 0
        // AppKit window numbers are not CG window IDs. Conservatively keep
        // automatic hover actions out of our visible interactive window frames.
        guard !ownInterfaceBlocksExternalHitTest(at: point) else { return nil }
        let reference = await tilingWorker.topmostReference(at: CGPoint(x: point.x, y: top - point.y), ownPID: ProcessInfo.processInfo.processIdentifier)
        return ownInterfaceBlocksExternalHitTest(at: point) ? nil : reference
    }
    private func ownInterfaceBlocksExternalHitTest(at point: CGPoint) -> Bool {
        let ownWindows = NSApp.windows.map { TilingPointerOcclusion.Window(frame: $0.frame, isVisible: $0.isVisible, ignoresMouseEvents: $0.ignoresMouseEvents) }
        return TilingPointerOcclusion.blocksExternalHitTest(at: point, ownWindows: ownWindows)
    }
    func raiseForTiling(_ window: Window, activate: Bool = true, token: TilingCancellationToken? = nil) async {
        guard token?.isCancelled != true else { return }
        if activate { NSRunningApplication(processIdentifier: window.pid)?.activate(options: []) }
        await tilingWorker.raise(tilingSnapshot(window), activate: activate, token: token)
    }
    func closeForTiling(_ window: Window, token: TilingCancellationToken? = nil) async -> Bool {
        await tilingWorker.close(tilingSnapshot(window), token: token)
    }
    private func tilingSnapshot(_ window: Window) -> TilingAXWorker.WindowSnapshot {
        .init(element: window.element, reference: window.reference, path: window.path, frame: window.frame)
    }
    private func mergeTilingMinimums(_ minimums: [String: CGSize]) {
        for (path, minimum) in minimums {
            let existing = learnedMinimums[path] ?? CGSize(width: 100, height: 80)
            learnedMinimums[path] = CGSize(width: max(existing.width, minimum.width), height: max(existing.height, minimum.height))
        }
    }
}
