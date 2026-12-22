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

    static func nearlyEqual(_ first: CGRect, _ second: CGRect, tolerance: CGFloat = 4) -> Bool {
        abs(first.minX - second.minX) <= tolerance && abs(first.minY - second.minY) <= tolerance &&
        abs(first.width - second.width) <= tolerance && abs(first.height - second.height) <= tolerance
    }
}
