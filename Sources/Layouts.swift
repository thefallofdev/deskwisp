import Cocoa
import ApplicationServices

@_silgen_name("_AXUIElementGetWindow")
func windowIDForAX(_ element: AXUIElement, _ identifier: UnsafeMutablePointer<CGWindowID>) -> AXError

enum LayoutStyle: String, Codable, CaseIterable, Identifiable {
    case columns, rows, focus, focusRight, focusTop, focusBottom, grid
    var id: String { rawValue }
    var title: String {
        switch self {
        case .columns: "Columns"
        case .rows: "Rows"
        case .focus: "Focus left"
        case .focusRight: "Focus right"
        case .focusTop: "Focus top"
        case .focusBottom: "Focus bottom"
        case .grid: "Grid"
        }
    }
    var usesSplit: Bool { [.focus, .focusRight, .focusTop, .focusBottom].contains(self) }
    func frames(in frame: CGRect, count: Int, gap: CGFloat, split: Double = 0.5) -> [CGRect] {
        guard count > 0 else { return [] }
        let gap = min(max(0, gap), min(frame.width, frame.height) / CGFloat(count + 1) / 2)
        let inset = frame.insetBy(dx: gap, dy: gap)
        guard count > 1 else { return [inset] }
        if self == .columns { return TileGeometry.columns(in: frame, count: count, gap: gap) }
        func rows(_ area: CGRect, _ n: Int) -> [CGRect] {
            let height = (area.height - gap * CGFloat(n - 1)) / CGFloat(n)
            return (0..<n).map { CGRect(x: area.minX, y: area.maxY - CGFloat($0 + 1) * height - CGFloat($0) * gap, width: area.width, height: height) }
        }
        func columns(_ area: CGRect, _ n: Int) -> [CGRect] {
            let width = (area.width - gap * CGFloat(n - 1)) / CGFloat(n)
            return (0..<n).map { CGRect(x: area.minX + CGFloat($0) * (width + gap), y: area.minY, width: width, height: area.height) }
        }
        if self == .rows { return rows(inset, count) }
        if self == .grid {
            let rowCount = Int(ceil(Double(count) / 2))
            let bands = rows(inset, rowCount)
            return bands.enumerated().flatMap { i, band in columns(band, min(2, count - i * 2)) }
        }
        let ratio = min(0.75, max(0.25, split))
        if self == .focus || self == .focusRight {
            let focusWidth = (inset.width - gap) * ratio
            let stackWidth = inset.width - gap - focusWidth
            if self == .focus {
                return [CGRect(x: inset.minX, y: inset.minY, width: focusWidth, height: inset.height)] + rows(CGRect(x: inset.minX + focusWidth + gap, y: inset.minY, width: stackWidth, height: inset.height), count - 1)
            }
            return rows(CGRect(x: inset.minX, y: inset.minY, width: stackWidth, height: inset.height), count - 1) + [CGRect(x: inset.maxX - focusWidth, y: inset.minY, width: focusWidth, height: inset.height)]
        }
        let focusHeight = (inset.height - gap) * ratio
        let stackHeight = inset.height - gap - focusHeight
        if self == .focusTop {
            return [CGRect(x: inset.minX, y: inset.maxY - focusHeight, width: inset.width, height: focusHeight)] + columns(CGRect(x: inset.minX, y: inset.minY, width: inset.width, height: stackHeight), count - 1)
        }
        return columns(CGRect(x: inset.minX, y: inset.maxY - stackHeight, width: inset.width, height: stackHeight), count - 1) + [CGRect(x: inset.minX, y: inset.minY, width: inset.width, height: focusHeight)]
    }
}

struct LayoutPreset: Codable, Identifiable, Equatable {
    var id = UUID()
    var name = "Daily desk"
    var style = LayoutStyle.focusRight
    var gap = 12.0
    // Optional fields retain compatibility with saved layouts from 0.2.
    var focusShare: Double? = 0.55
    var displayID: String?
    // Missing in older presets: automatic movement stays opt-in.
    var restoreOnReconnect: Bool?
    var split: Double { focusShare ?? 0.5 }
    var apps: [String?] = ["/System/Applications/Utilities/Terminal.app", "/System/Applications/Calendar.app", "/System/Applications/Notes.app"]
}

enum SingleWindowGeometry {
    static func frame(in visibleFrame: CGRect, gap: CGFloat) -> CGRect? {
        guard gap.isFinite, gap >= 0, visibleFrame.width > gap * 2 + 100,
              visibleFrame.height > gap * 2 + 80 else { return nil }
        return visibleFrame.insetBy(dx: gap, dy: gap)
    }
}

struct LayoutMatch {
    let style: LayoutStyle
    let split: Double
    let order: [Int]
    let error: Double
}

enum LayoutDetection {
    // Compare geometry only. No window titles, document contents, or screenshots are read.
    static func match(_ windows: [CGRect], in screen: CGRect) -> LayoutMatch? {
        guard (2...6).contains(windows.count), screen.width > 0, screen.height > 0 else { return nil }
        func permutations(_ values: [Int]) -> [[Int]] {
            if values.isEmpty { return [[]] }
            return values.flatMap { value in permutations(values.filter { $0 != value }).map { [value] + $0 } }
        }
        let orders = permutations(Array(windows.indices))
        var best: LayoutMatch?
        for style in LayoutStyle.allCases {
            let shares = style.usesSplit ? stride(from: 0.3, through: 0.7, by: 0.025).map { $0 } : [0.5]
            for split in shares {
                let targets = style.frames(in: screen, count: windows.count, gap: 12, split: split)
                let costs = targets.map { target in windows.map { rect in
                    pow((rect.midX - target.midX) / screen.width, 2) + pow((rect.midY - target.midY) / screen.height, 2) +
                    0.5 * pow((rect.width - target.width) / screen.width, 2) + 0.5 * pow((rect.height - target.height) / screen.height, 2)
                } }
                for order in orders {
                    let error = order.indices.reduce(0.0) { $0 + costs[$1][order[$1]] } / Double(windows.count)
                    if error < (best?.error ?? .infinity) { best = LayoutMatch(style: style, split: split, order: order, error: error) }
                }
            }
        }
        return best
    }
    static func belongs(_ rect: CGRect, to screen: CGRect, allScreens: [CGRect]) -> Bool {
        let area: (CGRect) -> Double = { let intersection = rect.intersection($0); return intersection.isNull ? 0 : intersection.width * intersection.height }
        let selected = area(screen)
        return selected > 0 && selected >= (allScreens.map(area).max() ?? 0)
    }
    static func visibleFraction(_ rect: CGRect, behind occluders: [CGRect]) -> Double {
        guard rect.width > 0, rect.height > 0 else { return 0 }
        var pieces = [rect]
        for cover in occluders {
            pieces = pieces.flatMap { piece -> [CGRect] in
                let cut = piece.intersection(cover)
                if cut.isNull || cut.isEmpty { return [piece] }
                return [CGRect(x: piece.minX, y: piece.minY, width: piece.width, height: cut.minY - piece.minY),
                        CGRect(x: piece.minX, y: cut.maxY, width: piece.width, height: piece.maxY - cut.maxY),
                        CGRect(x: piece.minX, y: cut.minY, width: cut.minX - piece.minX, height: cut.height),
                        CGRect(x: cut.maxX, y: cut.minY, width: piece.maxX - cut.maxX, height: cut.height)].filter { $0.width > 0 && $0.height > 0 }
            }
        }
        return pieces.reduce(0) { $0 + $1.width * $1.height } / (rect.width * rect.height)
    }
}

struct AppChoice: Identifiable {
    let url: URL
    var id: String { url.path }
    var name: String { url.deletingPathExtension().lastPathComponent }
    var icon: NSImage { NSWorkspace.shared.icon(forFile: url.path) }
}

struct DisplayChoice: Identifiable, Equatable {
    let id: String
    let number: Int
    let name: String
    let frame: CGRect
    let visibleFrame: CGRect
    var label: String { "\(number) · \(name) · \(Int(frame.width)) × \(Int(frame.height))" }
    @MainActor static func identifier(for screen: NSScreen) -> String {
        let display = (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0
        return CGDisplayCreateUUIDFromDisplayID(display).map { CFUUIDCreateString(nil, $0.takeRetainedValue()) as String } ?? String(display)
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

struct SingleWindowChoice: Identifiable {
    let id: WindowReference
    let name: String
}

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
    struct ApplyResult {
        let message: String
        var windows: [Window] = []
        var retryable = false
        var attemptedMove = false
    }
    var originals: [Original] = []
    var learnedMinimums: [String: CGSize] = [:]
    let tilingWorker = TilingAXWorker()
    var tilingHistory = TilingUndoHistory<Original>()
    var undoBaseline: TilingUndoBaseline?
    var canUndo: Bool { !tilingHistory.isEmpty }
    private var primaryTop: CGFloat { NSScreen.screens.first?.frame.maxY ?? 0 }
    func flip(_ rect: CGRect) -> CGRect { CGRect(x: rect.minX, y: primaryTop - rect.maxY, width: rect.width, height: rect.height) }
    func attribute(_ element: AXUIElement, _ key: String) -> CFTypeRef? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, key as CFString, &value) == .success ? value : nil
    }
    func frame(of window: AXUIElement) -> CGRect? {
        guard let position = attribute(window, kAXPositionAttribute), let size = attribute(window, kAXSizeAttribute),
              CFGetTypeID(position) == AXValueGetTypeID(), CFGetTypeID(size) == AXValueGetTypeID() else { return nil }
        var point = CGPoint.zero; var dimensions = CGSize.zero
        guard AXValueGetValue(position as! AXValue, .cgPoint, &point), AXValueGetValue(size as! AXValue, .cgSize, &dimensions) else { return nil }
        return CGRect(origin: point, size: dimensions)
    }
    func set(_ window: AXUIElement, frame: CGRect) -> Bool {
        var point = frame.origin; var size = frame.size
        guard let position = AXValueCreate(.cgPoint, &point), let dimensions = AXValueCreate(.cgSize, &size) else { return false }
        _ = AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, dimensions)
        let moved = AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, position)
        let sized = AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, dimensions)
        return moved == .success && sized == .success
    }
    // nil gathers eligible windows across the currently visible desktops only.
    // Detection still supplies a screen so it describes that monitor alone.
    func scan(screen: NSScreen? = nil, exposedOnly: Bool) -> [Window] {
        guard AXIsProcessTrusted() else { return [] }
        let info = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        let ownPID = ProcessInfo.processInfo.processIdentifier
        let normal = info.filter { ($0[kCGWindowLayer as String] as? Int) == 0 && ($0[kCGWindowOwnerPID as String] as? Int32) != ownPID }
        var ids: Set<CGWindowID> = []
        var pids: Set<pid_t> = []
        var occluders: [CGRect] = []
        for item in normal {
            guard let number = item[kCGWindowNumber as String] as? NSNumber,
                  let bounds = item[kCGWindowBounds as String] as? [String: Any],
                  let rect = CGRect(dictionaryRepresentation: bounds as CFDictionary), rect.width > 100, rect.height > 80 else { continue }
            if !exposedOnly || LayoutDetection.visibleFraction(rect, behind: occluders) >= 0.22 {
                ids.insert(number.uint32Value)
                if let pid = item[kCGWindowOwnerPID as String] as? NSNumber { pids.insert(pid.int32Value) }
            }
            occluders.append(rect)
        }
        var result: [Window] = []
        for app in NSWorkspace.shared.runningApplications where pids.contains(app.processIdentifier) && app.activationPolicy == .regular && app.processIdentifier != ownPID && !app.isHidden {
            guard let path = app.bundleURL?.path else { continue }
            let application = AXUIElementCreateApplication(app.processIdentifier)
            AXUIElementSetMessagingTimeout(application, 0.2)
            let windows = attribute(application, kAXWindowsAttribute) as? [AXUIElement] ?? []
            for window in windows {
                var id: CGWindowID = 0
                guard windowIDForAX(window, &id) == .success, ids.contains(id),
                      (attribute(window, "AXFullScreen") as? Bool) != true,
                      (attribute(window, kAXMinimizedAttribute) as? Bool) != true,
                      (attribute(window, kAXSubroleAttribute) as? String) == kAXStandardWindowSubrole,
                      let axFrame = frame(of: window) else { continue }
                let cocoaFrame = flip(axFrame)
                if let screen, !LayoutDetection.belongs(cocoaFrame, to: screen.frame, allScreens: NSScreen.screens.map(\.frame)) { continue }
                var resizable = DarwinBoolean(false), movable = DarwinBoolean(false)
                guard AXUIElementIsAttributeSettable(window, kAXSizeAttribute as CFString, &resizable) == .success,
                      AXUIElementIsAttributeSettable(window, kAXPositionAttribute as CFString, &movable) == .success,
                      resizable.boolValue, movable.boolValue else { continue }
                result.append(Window(element: window, id: id, pid: app.processIdentifier, path: path, frame: cocoaFrame))
            }
        }
        return result
    }
    func apply(_ preset: LayoutPreset, screen: NSScreen, captured: [WindowReference]? = nil, preservingUndo: Bool = false) -> ApplyResult {
        guard AXIsProcessTrusted() else { return ApplyResult(message: "Enable Device Control access before arranging windows.") }
        let available = scan(exposedOnly: false)
        let references: [WindowReference]
        do {
            references = try WindowSelection.resolve(preset.apps, among: available.map { WindowCandidate(reference: $0.reference, path: $0.path) }, remembered: captured)
        } catch let error as WindowSelection.Failure {
            return ApplyResult(message: error.message, retryable: error.retryable)
        } catch { return ApplyResult(message: "Could not identify this layout’s windows.") }
        let selected = references.compactMap { reference in available.first { $0.reference == reference } }
        guard selected.count == preset.apps.count else { return ApplyResult(message: "The available windows changed. Try again.", retryable: true) }
        let destinations = preset.style.frames(in: screen.visibleFrame, count: selected.count, gap: preset.gap, split: preset.split)
        let old = selected.map { Original(window: $0.element, reference: $0.reference, frame: flip($0.frame)) }
        if !preservingUndo { originals = [] }
        originals += old.filter { original in !originals.contains { $0.reference == original.reference } }
        var constrained = false
        for (window, cocoaFrame) in zip(selected, destinations) {
            let target = flip(cocoaFrame)
            guard set(window.element, frame: target) else {
                for previous in old { _ = set(previous.window, frame: previous.frame) }
                return ApplyResult(message: "An app refused the layout. Previous positions were restored where possible.", attemptedMove: true)
            }
            if let actual = frame(of: window.element), abs(actual.width - target.width) > 6 || abs(actual.height - target.height) > 6 || abs(actual.minX - target.minX) > 6 || abs(actual.minY - target.minY) > 6 { constrained = true }
        }
        return ApplyResult(message: constrained ? "Windows moved to \(screen.localizedName). An app’s minimum size or position constraint prevents exact spacing. Undo is available." : "\(selected.count) windows moved and aligned on \(screen.localizedName).", windows: selected, attemptedMove: true)
    }
    func insetWindow(_ reference: WindowReference, on screen: NSScreen, gap: CGFloat) -> String {
        guard AXIsProcessTrusted() else { return "Enable Device Control access before arranging windows." }
        guard let destination = SingleWindowGeometry.frame(in: screen.visibleFrame, gap: gap) else {
            return "This display is too small for that gap. Choose a smaller gap."
        }
        guard let window = scan(screen: screen, exposedOnly: false).first(where: { $0.reference == reference }) else {
            return "That window is no longer on this display’s current desktop. Refresh the window list."
        }
        let original = Original(window: window.element, reference: reference, frame: flip(window.frame))
        let target = flip(destination)
        guard set(window.element, frame: target) else {
            _ = set(window.element, frame: original.frame)
            return "This app refused the new size or position. Its previous frame was restored where possible."
        }
        originals = [original]
        if let actual = frame(of: window.element),
           abs(actual.width - target.width) > 6 || abs(actual.height - target.height) > 6 ||
           abs(actual.minX - target.minX) > 6 || abs(actual.minY - target.minY) > 6 {
            return "Window adjusted, but the app’s size or position limits prevent exact spacing. Undo is available."
        }
        return "Window inset by \(Int(gap)) pt on \(screen.localizedName). Undo is available."
    }
    func undo() -> String {
        guard !originals.isEmpty else { return "No layout to undo yet." }
        let snapshot = originals; originals.removeAll()
        let restored = snapshot.map { set($0.window, frame: $0.frame) }.allSatisfy { $0 }
        return restored ? "Previous window positions restored." : "Some windows could not be restored; they may have closed."
    }
}
