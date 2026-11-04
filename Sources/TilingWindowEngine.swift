import Cocoa
import ApplicationServices

extension WindowArranger {
    struct Placement {
        let window: Window
        let frame: CGRect // AppKit coordinates, on a currently visible desktop.
    }
    struct PlacementResult {
        var succeeded: Bool
        var refused: [WindowReference] = []
        var message: String
        var retryable = false
        var placedFrames: [WindowReference: CGRect] = [:] // Verified AppKit coordinates.
    }

    func minimumSize(for window: Window) -> CGSize {
        // Automatic scans read AXMinSize on their dedicated worker. Geometry
        // and settings never wait on another application's Accessibility IPC.
        learnedMinimums[window.path] ?? CGSize(width: 100, height: 80)
    }

    // Preflight the whole transaction, then roll the whole transaction back if
    // any app refuses. A learned minimum is used on subsequent transactions.
    func place(_ placements: [Placement], preservingUndo: Bool = true, captureUndo: Bool = true) -> PlacementResult {
        guard AXIsProcessTrusted() else { return .init(succeeded: false, message: "Enable Device Control access before arranging windows.") }
        guard !placements.isEmpty else { return .init(succeeded: true, message: "No windows to arrange.") }
        let visible = Set(scan(exposedOnly: false).map(\.reference))
        guard Set(placements.map { $0.window.reference }).count == placements.count,
              placements.allSatisfy({ visible.contains($0.window.reference) && $0.frame.width.isFinite && $0.frame.height.isFinite && $0.frame.width > 0 && $0.frame.height > 0 && $0.frame.origin.x.isFinite && $0.frame.origin.y.isFinite }) else {
            return .init(succeeded: false, message: "The visible windows changed. Try arranging again.")
        }
        let tooSmall = placements.filter {
            let minimum = minimumSize(for: $0.window)
            return $0.frame.width + 4 < minimum.width || $0.frame.height + 4 < minimum.height
        }
        guard tooSmall.isEmpty else { return .init(succeeded: false, refused: tooSmall.map { $0.window.reference }, message: "An app needs more room. It will stay floating.") }
        let before = placements.compactMap { placement -> Original? in
            guard let original = frame(of: placement.window.element) else { return nil }
            return Original(window: placement.window.element, reference: placement.window.reference, frame: original)
        }
        guard before.count == placements.count else { return .init(succeeded: false, message: "A window closed before it could be arranged.") }
        var refused: [WindowReference] = []
        for placement in placements {
            let target = flip(placement.frame)
            let accepted = set(placement.window.element, frame: target)
            guard accepted, let actual = frame(of: placement.window.element) else { refused.append(placement.window.reference); break }
            if !Self.nearlyEqual(actual, target) {
                // Position restrictions alone are not minimum sizes. Ignore a
                // transient refusal to shrink a window from a full-screen size.
                var minimum = minimumSize(for: placement.window)
                if actual.width > target.width + 4 && actual.width < (NSScreen.screens.map { $0.visibleFrame.width }.max() ?? .infinity) * 0.95 { minimum.width = actual.width }
                if actual.height > target.height + 4 && actual.height < (NSScreen.screens.map { $0.visibleFrame.height }.max() ?? .infinity) * 0.95 { minimum.height = actual.height }
                learnedMinimums[placement.window.path] = minimum
                refused.append(placement.window.reference)
                break
            }
        }
        guard refused.isEmpty else {
            for old in before { _ = set(old.window, frame: old.frame) }
            return .init(succeeded: false, refused: refused, message: "An app refused its tile. Previous positions were restored; it will stay floating.")
        }
        if captureUndo {
            if !preservingUndo { originals.removeAll() }
            originals += before.filter { old in !originals.contains { $0.reference == old.reference } }
        }
        return .init(succeeded: true, message: "\(placements.count) windows arranged. Undo is available.")
    }

    static func nearlyEqual(_ first: CGRect, _ second: CGRect, tolerance: CGFloat = 4) -> Bool {
        abs(first.minX - second.minX) <= tolerance && abs(first.minY - second.minY) <= tolerance &&
        abs(first.width - second.width) <= tolerance && abs(first.height - second.height) <= tolerance
    }

    func frontmostReference() -> WindowReference? {
        guard let app = NSWorkspace.shared.frontmostApplication, app.processIdentifier != ProcessInfo.processInfo.processIdentifier else { return nil }
        let application = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(application, 0.1)
        guard let value = attribute(application, kAXFocusedWindowAttribute), CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        var id: CGWindowID = 0
        guard windowIDForAX(value as! AXUIElement, &id) == .success else { return nil }
        return WindowReference(id: id, pid: app.processIdentifier)
    }

    func raise(_ window: Window) {
        NSRunningApplication(processIdentifier: window.pid)?.activate(options: [])
        _ = AXUIElementPerformAction(window.element, kAXRaiseAction as CFString)
        _ = AXUIElementSetAttributeValue(AXUIElementCreateApplication(window.pid), kAXFocusedWindowAttribute as CFString, window.element)
    }
}
