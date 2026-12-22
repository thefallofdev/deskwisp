import Cocoa
import ApplicationServices

@_silgen_name("_AXUIElementGetWindow")
func windowIDForAX(_ element: AXUIElement, _ identifier: UnsafeMutablePointer<CGWindowID>) -> AXError

enum LayoutDetection {
    /// A window belongs to the display that holds most of it.
    static func belongs(_ rect: CGRect, to screen: CGRect, allScreens: [CGRect]) -> Bool {
        let area: (CGRect) -> Double = { let intersection = rect.intersection($0); return intersection.isNull ? 0 : intersection.width * intersection.height }
        let selected = area(screen)
        return selected > 0 && selected >= (allScreens.map(area).max() ?? 0)
    }
}

struct DisplayChoice: Identifiable, Equatable {
    let id: String
    let number: Int
    let name: String
    let frame: CGRect
    let visibleFrame: CGRect
    @MainActor static func identifier(for screen: NSScreen) -> String {
        let display = (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0
        return CGDisplayCreateUUIDFromDisplayID(display).map { CFUUIDCreateString(nil, $0.takeRetainedValue()) as String } ?? String(display)
    }
    /// The lid's own display, as opposed to one a dock brings.
    var isBuiltIn: Bool {
        guard let uuid = CFUUIDCreateFromString(nil, id as CFString) else { return false }
        return CGDisplayIsBuiltin(CGDisplayGetDisplayIDFromUUID(uuid)) != 0
    }
    @MainActor static func screen(id: String) -> NSScreen? {
        NSScreen.screens.first { identifier(for: $0) == id }
    }
    @MainActor static func current() -> [Self] {
        NSScreen.screens.enumerated().map { i, screen in
            Self(id: identifier(for: screen), number: i + 1, name: screen.localizedName, frame: screen.frame, visibleFrame: screen.visibleFrame)
        }
    }
}

/// Reads and moves windows for tiling and desks. Every Accessibility call runs on
/// `tilingWorker`, so a slow app never holds up the mouse or the interface.
@MainActor final class WindowArranger {
    struct Window {
        let element: AXUIElement
        let id: CGWindowID
        let pid: pid_t
        let path: String
        let frame: CGRect // AppKit coordinates
        var reference: WindowReference { WindowReference(id: id, pid: pid) }
    }
    struct Original { let window: AXUIElement; let reference: WindowReference; let frame: CGRect }
    var learnedMinimums: [String: CGSize] = [:]
    let tilingWorker = TilingAXWorker()
    var tilingHistory = TilingUndoHistory<Original>()
    var undoBaseline: TilingUndoBaseline?
    var canUndo: Bool { !tilingHistory.isEmpty }
    func flip(_ rect: CGRect) -> CGRect {
        CGRect(x: rect.minX, y: (NSScreen.screens.first?.frame.maxY ?? 0) - rect.maxY, width: rect.width, height: rect.height)
    }
}
