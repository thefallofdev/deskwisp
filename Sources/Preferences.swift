import Cocoa
import Observation

enum MouseAction: String, CaseIterable, Codable, Identifiable {
    case previousSpace, nextSpace, missionControl, back, forward, copy, paste, native
    var id: String { rawValue }
    var title: String {
        switch self {
        case .previousSpace: "Previous Space"
        case .nextSpace: "Next Space"
        case .missionControl: "Mission Control"
        case .back: "Back"
        case .forward: "Forward"
        case .copy: "Copy"
        case .paste: "Paste"
        case .native: "Leave unchanged"
        }
    }
    var symbol: String {
        switch self {
        case .previousSpace, .back: "arrow.left"
        case .nextSpace, .forward: "arrow.right"
        case .missionControl: "rectangle.3.group"
        case .copy: "doc.on.doc"
        case .paste: "doc.on.clipboard"
        case .native: "cursorarrow"
        }
    }
}

struct MouseBinding: Codable, Identifiable, Equatable {
    var id: String
    var button: Int
    var command: Bool
    var action: MouseAction
    var label: String { (command ? "⌘  +  " : "") + (button == 3 ? "Middle click" : "Mouse \(button)") }
    static let defaults: [Self] = [
        .init(id: "cmd4", button: 4, command: true, action: .previousSpace),
        .init(id: "cmd5", button: 5, command: true, action: .nextSpace),
        .init(id: "cmd3", button: 3, command: true, action: .missionControl),
        .init(id: "4", button: 4, command: false, action: .back),
        .init(id: "5", button: 5, command: false, action: .forward)
    ]
}

struct Preferences: Codable, Equatable {
    var mouseEnabled = true
    var spacesEnabled = true
    var keyboardSpaces = true
    var scrollEnabled = true
    var smoothScroll = true
    var reverseVertical = false
    var reverseHorizontal = false
    var scrollSpeed = 1.0
    var smoothness = 0.065
    var bindings = MouseBinding.defaults
    var tileGap = 12.0
    var tileApplications = ["com.apple.Terminal", "com.apple.iCal", "com.apple.Notes"]
    static let key = "Preferences.v2"
    mutating func useScrollPreset(_ preset: ScrollFeel) {
        scrollEnabled = true; smoothScroll = true
        scrollSpeed = preset.speed; smoothness = preset.response
    }

    static func load(from defaults: UserDefaults = .standard) -> Self {
        if let data = defaults.data(forKey: key), let decoded = try? JSONDecoder().decode(Self.self, from: data) { return decoded.validated }
        let legacy = defaults.data(forKey: "Preferences.v1") ?? UserDefaults(suiteName: "local.andrew.spacesnap.next")?.data(forKey: "Preferences.v1")
        guard let legacy, var decoded = try? JSONDecoder().decode(Self.self, from: legacy) else { return Self() }
        decoded.useScrollPreset(.smooth)
        return decoded.validated
    }

    var validated: Self {
        var result = self
        result.scrollSpeed = scrollSpeed.isFinite ? min(3, max(0.25, scrollSpeed)) : 1
        result.smoothness = smoothness.isFinite ? min(0.12, max(0.025, smoothness)) : 0.065
        result.tileGap = tileGap.isFinite ? min(32, max(0, tileGap)) : 12
        // Fixed trigger identities prevent malformed preferences creating duplicate or primary-button mappings.
        result.bindings = MouseBinding.defaults.map { original in
            var binding = original
            if let saved = bindings.first(where: { $0.id == original.id }) { binding.action = saved.action }
            return binding
        }
        if tileApplications.count != 3 { result.tileApplications = Self().tileApplications }
        return result
    }
    func action(button: Int64, flags: CGEventFlags) -> MouseAction? {
        let relevant = flags.intersection([.maskCommand, .maskControl, .maskAlternate, .maskShift])
        guard relevant == [] || relevant == .maskCommand else { return nil }
        return bindings.first { $0.button == Int(button) + 1 && $0.command == relevant.contains(.maskCommand) }?.action
    }
}

enum ScrollFeel: String, CaseIterable, Identifiable {
    case precise = "Precise", smooth = "Smooth", fast = "Fast"
    var id: String { rawValue }
    var speed: Double { switch self { case .precise: 0.65; case .smooth: 1; case .fast: 1.4 } }
    var response: Double { switch self { case .precise: 0.038; case .smooth: 0.065; case .fast: 0.07 } }
}

// Original, critically damped distance follower. Adding wheel travel preserves velocity,
// so repeated notches blend instead of restarting an ease-out on every wheel event.
struct ScrollIntegrator {
    private var horizontal = Axis()
    private var vertical = Axis()
    var x: Double { horizontal.remaining }
    var y: Double { vertical.remaining }
    var isEmpty: Bool { horizontal.empty && vertical.empty }
    mutating func add(x: Double, y: Double) { horizontal.add(x); vertical.add(y) }
    mutating func step(seconds: Double, response: Double) -> (x: Double, y: Double) {
        (horizontal.step(seconds, response), vertical.step(seconds, response))
    }
    mutating func reset() { horizontal = Axis(); vertical = Axis() }
    private struct Axis {
        var remaining = 0.0
        var velocity = 0.0
        var empty: Bool { abs(remaining) < 0.01 && abs(velocity) < 0.1 }
        mutating func add(_ distance: Double) {
            guard distance.isFinite else { return }
            if remaining * distance < 0 { remaining = 0; velocity = 0 }
            remaining = min(4000, max(-4000, remaining + distance))
        }
        mutating func step(_ seconds: Double, _ response: Double) -> Double {
            guard seconds > 0 else { return 0 }
            if abs(remaining) < 0.02 && abs(velocity) < 0.5 {
                let end = remaining; remaining = 0; velocity = 0; return end
            }
            let rate = 1 / max(0.005, response)
            let coefficient = rate * remaining - velocity
            let decay = exp(-rate * seconds)
            let next = (remaining + coefficient * seconds) * decay
            velocity = (velocity + rate * coefficient * seconds) * decay
            let delta = remaining - next
            remaining = next
            return delta
        }
    }
}

// Use wheel event cadence rather than already-accelerated macOS point deltas.
// A slow notch is deliberate; sustained fast turns cover more of the document.
struct WheelAcceleration {
    private var lastTime: Double?
    private var direction = 0.0
    private var intervals: [Double] = []
    mutating func distance(sign: Double, time: Double, speed: Double) -> Double {
        guard sign != 0 else { return 0 }
        let polarity = sign > 0 ? 1.0 : -1.0
        let interval = lastTime.map { time - $0 } ?? 1
        if polarity != direction || interval > 0.22 || interval <= 0 { intervals = [0.16] }
        else { intervals.append(max(0.008, interval)); intervals = Array(intervals.suffix(4)) }
        direction = polarity; lastTime = time
        let average = intervals.reduce(0, +) / Double(intervals.count)
        let cadence = min(1, max(0, (1 / average - 6) / 44))
        return polarity * (90 + 100 * cadence) * speed
    }
    mutating func reset() { self = Self() }
}

enum TileGeometry {
    // AppKit coordinates; conversion to Accessibility's top-left origin happens at the boundary.
    static func columns(in frame: CGRect, count: Int = 3, gap: CGFloat) -> [CGRect] {
        guard count > 0 else { return [] }
        let safeGap = min(max(0, gap), frame.width / CGFloat(count + 1) / 2)
        let width = (frame.width - safeGap * CGFloat(count + 1)) / CGFloat(count)
        return (0..<count).map { index in
            CGRect(x: frame.minX + safeGap + CGFloat(index) * (width + safeGap), y: frame.minY + safeGap,
                   width: width, height: max(1, frame.height - safeGap * 2))
        }
    }
}
