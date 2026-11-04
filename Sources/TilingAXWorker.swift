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

enum TilingReflowScheduling: Equatable {
    case ignore, afterCurrentPass, dispatch
    static func forced(running: Bool, applyingSetup: Bool, busy: Bool, alreadyQueued: Bool) -> Self {
        guard running, !applyingSetup else { return .ignore }
        if busy { return .afterCurrentPass }
        return alreadyQueued ? .ignore : .dispatch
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
    init(target: CGRect) { self.target = target }

    mutating func observe(_ frame: CGRect?, elapsed: TimeInterval) -> Decision {
        if let frame, Self.matches(frame, target) { latest = frame; return .matched }
        if let frame, let latest, Self.matches(frame, latest, tolerance: 1) { stableSamples += 1 }
        else { changedAt = elapsed; stableSamples = frame == nil ? 0 : 1 }
        latest = frame
        guard elapsed >= Self.maximumWait else { return .pending }
        return finish(elapsed: elapsed)
    }
    func finish(elapsed: TimeInterval) -> Decision {
        return stableSamples >= 3 && elapsed - changedAt >= 0.08 ? .stableMismatch : .unconfirmed
    }
    private static func matches(_ first: CGRect, _ second: CGRect, tolerance: CGFloat = 4) -> Bool {
        abs(first.minX - second.minX) <= tolerance && abs(first.minY - second.minY) <= tolerance &&
            abs(first.width - second.width) <= tolerance && abs(first.height - second.height) <= tolerance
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
    }
    struct ScanResult: @unchecked Sendable {
        var windows: [WindowSnapshot] = []
        var minimums: [String: CGSize] = [:]
    }
    struct PlaceResult: @unchecked Sendable {
        var revision: UInt64 = 0
        var succeeded = false
        var refused: [WindowReference] = []
        var originals: [OriginalSnapshot] = []
        var minimums: [String: CGSize] = [:]
        var message = "The visible windows changed. Try arranging again."
        var retryable = false
    }

    private let queue = DispatchQueue(label: "local.deskwisp.tiling-accessibility", qos: .userInitiated)
    func prepareForManualLayout() async {
        await withCheckedContinuation { continuation in
            queue.async { _ = self.mutations.beginMutation(); continuation.resume() }
        }
    }
    private var mutations = TilingMutationPolicy()

    func scan(applications: [ApplicationSnapshot], primaryTop: CGFloat, screens: [CGRect]) async -> ScanResult {
        await withCheckedContinuation { continuation in
            queue.async {
                guard AXIsProcessTrusted() else { continuation.resume(returning: ScanResult()); return }
                let visible = Self.visibleReferences()
                var result = ScanResult()
                for app in applications where visible.contains(where: { $0.pid == app.pid }) {
                    let application = AXUIElementCreateApplication(app.pid)
                    AXUIElementSetMessagingTimeout(application, 0.15)
                    let windows = Self.attribute(application, kAXWindowsAttribute) as? [AXUIElement] ?? []
                    for window in windows {
                        AXUIElementSetMessagingTimeout(window, 0.15)
                        guard let reference = Self.reference(for: window), reference.pid == app.pid, visible.contains(reference),
                              Self.standardWindow(window) == true,
                              (Self.attribute(window, "AXFullScreen") as? Bool) != true,
                              (Self.attribute(window, kAXMinimizedAttribute) as? Bool) != true,
                              let frame = Self.frame(of: window), frame.width > 100, frame.height > 80 else { continue }
                        var resizable = DarwinBoolean(false), movable = DarwinBoolean(false)
                        guard AXUIElementIsAttributeSettable(window, kAXSizeAttribute as CFString, &resizable) == .success,
                              AXUIElementIsAttributeSettable(window, kAXPositionAttribute as CFString, &movable) == .success,
                              resizable.boolValue, movable.boolValue else { continue }
                        let cocoaFrame = Self.flip(frame, primaryTop: primaryTop)
                        guard screens.contains(where: { $0.intersects(cocoaFrame) }) else { continue }
                        result.windows.append(WindowSnapshot(element: window, reference: reference, path: app.path, frame: cocoaFrame))
                        let minimum = Self.minimumSize(of: window, learned: result.minimums[app.path])
                        result.minimums[app.path] = minimum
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

    func topmostReference(at point: CGPoint, ownPID: pid_t, interactiveOwnWindows: Set<UInt32>) async -> WindowReference? {
        await withCheckedContinuation { continuation in
            queue.async {
                let info = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
                let top = info.first { item in
                    guard let pid = item[kCGWindowOwnerPID as String] as? NSNumber,
                          let id = item[kCGWindowNumber as String] as? NSNumber,
                          pid.int32Value != ownPID || interactiveOwnWindows.contains(id.uint32Value),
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
            if nearlyEqual(before[index].frame, placement.frame) { continue }
            attempted.append(before[index])
            var write = set(placement.window.element, reference: placement.window.reference, frame: placement.frame, token: token)
            attempted[attempted.count - 1].commandedFrame = write.commandedFrame
            var settlement = settle(placement.window, target: placement.frame, token: token)
            if settlement.decision != .matched, write.finalSize == .success,
               let actual = settlement.actual, !token.isCancelled,
               abs(actual.width - placement.frame.width) <= 4, abs(actual.height - placement.frame.height) <= 4 {
                // An accepted resize can release an edge restriction from the
                // old size. Correct position once with the size now verified.
                write.positionRepair = repairPosition(placement.window, target: placement.frame, expected: actual, token: token)
                if write.positionRepair == .success { attempted[attempted.count - 1].commandedFrame = placement.frame }
                if write.positionRepair != nil { settlement = settle(placement.window, target: placement.frame, token: token) }
            }
            guard settlement.decision == .matched, !token.isCancelled else {
                let confirmedConstraint = settlement.decision == .stableMismatch && write.accepted && !settlement.unavailable
                if !token.isCancelled, confirmedConstraint, let actual = settlement.actual,
                   !nearlyEqual(actual, before[index].frame) {
                    var minimum = result.minimums[placement.window.path] ?? CGSize(width: 100, height: 80)
                    if actual.width > placement.frame.width + 4 && actual.width < (screenSizes.map(\.width).max() ?? .infinity) * 0.95 { minimum.width = max(minimum.width, actual.width) }
                    if actual.height > placement.frame.height + 4 && actual.height < (screenSizes.map(\.height).max() ?? .infinity) * 0.95 { minimum.height = max(minimum.height, actual.height) }
                    result.minimums[placement.window.path] = minimum
                }
                if !token.isCancelled, confirmedConstraint || write.hasPermanentFailure { result.refused = [placement.window.reference] }
                _ = rollback(attempted, preservingManualChanges: token.isCancelled)
                result.retryable = !token.isCancelled && !confirmedConstraint && !write.hasPermanentFailure
                if token.isCancelled { result.message = "Arranging cancelled. Previous positions were restored where visible." }
                else {
                    let reason = confirmedConstraint ? "kept a different size or position" : write.hasPermanentFailure ? "does not support this adjustment" : "did not confirm the adjustment in time"
                    let actual = settlement.actual.map(frameDescription) ?? "unavailable"
                    let enhancedState = enhancedUI.first { $0.pid == placement.window.reference.pid }?.diagnostic ?? "not read"
                    result.message = "\(appName(placement.window.path)) \(reason). Requested \(frameDescription(placement.frame)); observed \(actual). AX \(write.statusDescription). Enhanced UI \(enhancedState). Previous positions were restored where visible." + (result.refused.isEmpty ? " Retile can retry." : " This window will stay floating.")
                }
                return result
            }
            // Geometry is authoritative even if a short AX message timeout
            // reported failure after the app had already accepted the change.
            attempted[attempted.count - 1].commandedFrame = placement.frame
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
        var commandedFrame: CGRect?
        var accepted: Bool { (position == .success || positionRepair == .success) && finalSize == .success }
        var hasPermanentFailure: Bool {
            [initialSize, position, finalSize, positionRepair].contains { error in
                guard let error else { return false }
                return [.attributeUnsupported, .notImplemented, .illegalArgument].contains(error)
            }
        }
        var statusDescription: String {
            "size \(describe(initialSize)), move \(describe(position)), resize \(describe(finalSize))" + (positionRepair.map { ", corrective move \(describe($0))" } ?? "")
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
            if let expected { return self.frame(of: element).map { TilingMutationPolicy.frameIsUnchanged($0, lastCommanded: expected) } == true }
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
    private struct SettlementResult {
        var decision: TilingFrameSettlement.Decision
        var actual: CGRect?
        var unavailable = false
    }
    private static func settle(_ window: WindowSnapshot, target: CGRect, token: TilingCancellationToken?) -> SettlementResult {
        let started = ProcessInfo.processInfo.systemUptime
        var settlement = TilingFrameSettlement(target: target)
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
    func placeForTiling(_ placements: [Placement], preservingUndo: Bool = true, captureUndo: Bool = true, token: TilingCancellationToken) async -> PlacementResult {
        let top = NSScreen.screens.first?.frame.maxY ?? 0
        let snapshot = placements.map { placement in
            TilingAXWorker.PlacementSnapshot(window: tilingSnapshot(placement.window), frame: CGRect(x: placement.frame.minX, y: top - placement.frame.maxY, width: placement.frame.width, height: placement.frame.height))
        }
        let result = await tilingWorker.place(snapshot, learned: learnedMinimums, screenSizes: NSScreen.screens.map { $0.visibleFrame.size }, token: token)
        mergeTilingMinimums(result.minimums)
        if result.succeeded && token.isCancelled {
            await tilingWorker.rollbackCancelled(result)
            return .init(succeeded: false, message: "Arranging cancelled. Previous positions were restored where visible.")
        }
        if result.succeeded && captureUndo {
            if !preservingUndo { originals.removeAll() }
            originals += result.originals.filter { old in !originals.contains { $0.reference == old.reference } }.map { .init(window: $0.element, reference: $0.reference, frame: $0.frame) }
        }
        return .init(succeeded: result.succeeded, refused: result.refused, message: result.message, retryable: result.retryable)
    }
    func undoForTiling() async -> String {
        guard !originals.isEmpty else { return "No layout to undo yet." }
        let snapshot = originals.map { TilingAXWorker.OriginalSnapshot(element: $0.window, reference: $0.reference, frame: $0.frame) }
        originals.removeAll()
        let restored = await tilingWorker.restore(snapshot)
        return restored ? "Previous window positions restored." : "Some windows could not be restored because they closed or left the visible desktop."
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
        let interactive = Set(NSApp.windows.filter { $0.isVisible && !$0.ignoresMouseEvents && $0.windowNumber > 0 }.map { UInt32($0.windowNumber) })
        return await tilingWorker.topmostReference(at: CGPoint(x: point.x, y: top - point.y), ownPID: ProcessInfo.processInfo.processIdentifier, interactiveOwnWindows: interactive)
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
