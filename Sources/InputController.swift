import Cocoa
import ApplicationServices
import QuartzCore

@MainActor final class InputController: NSObject {
    var preferences = Preferences()
    let spaces = SpaceSwitcher()
    var onAction: ((String) -> Void)?
    var onFailure: ((String) -> Void)?
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var capturedButtons: Set<Int64> = []
    private var capturedKeys: Set<Int64> = []
    private var scroll = ScrollIntegrator()
    private var scrollLink: CADisplayLink?
    private var scrollFallback: Timer?
    private var accelerationX = WheelAcceleration()
    private var accelerationY = WheelAcceleration()
    private var anchorPoint = CGPoint.zero
    private var targetBounds = CGRect.null
    private var scrollPoint = CGPoint.zero
    private var scrollFlags: CGEventFlags = []
    private var lastTick = 0.0
    private var lastWheel = 0.0
    private var scrollStarted = false
    private var residualX = 0.0
    private var residualY = 0.0
    private var scrollPID: pid_t = 0
    private(set) var active = false
    private var recovery = InputTapRecovery()

    func start() -> Bool {
        guard !active, AXIsProcessTrusted() else { return active }
        spaces.reset(); recovery.reset()
        let types: [CGEventType] = [.otherMouseDown, .otherMouseUp, .otherMouseDragged, .scrollWheel, .keyDown, .keyUp, .leftMouseDown, .rightMouseDown]
        let mask = types.reduce(CGEventMask(0)) { $0 | (CGEventMask(1) << $1.rawValue) }
        // A single main-run-loop tap owns all mutable event state. Synthetic events are tagged.
        guard let newTap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
                                            eventsOfInterest: mask, callback: inputCallback,
                                            userInfo: Unmanaged.passUnretained(self).toOpaque()),
              let newSource = CFMachPortCreateRunLoopSource(nil, newTap, 0) else { return false }
        tap = newTap; source = newSource
        CFRunLoopAddSource(CFRunLoopGetMain(), newSource, .commonModes)
        CGEvent.tapEnable(tap: newTap, enable: true)
        active = true
        return true
    }

    func stop() {
        cancelScroll()
        spaces.stop()
        if let tap { CGEvent.tapEnable(tap: tap, enable: false); CFMachPortInvalidate(tap) }
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        tap = nil; source = nil; active = false
        capturedButtons.removeAll(); capturedKeys.removeAll();
    }

    func update(_ value: Preferences) { cancelScroll(); preferences = value }

    func handle(_ type: CGEventType, _ event: CGEvent) -> Unmanaged<CGEvent>? {
        let pass = Unmanaged.passUnretained(event)
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            resumeAfterInterruption(); return pass
        }
        guard active, event.getIntegerValueField(.eventSourceUserData) != spaceSnapEventTag else { return pass }
        if type == .scrollWheel { return handleScroll(event) ? nil : pass }
        if type == .otherMouseUp || type == .otherMouseDragged {
            let button = event.getIntegerValueField(.mouseEventButtonNumber)
            if capturedButtons.contains(button) {
                if type == .otherMouseUp { capturedButtons.remove(button) }
                return nil
            }
        }
        if type == .keyUp, capturedKeys.remove(event.getIntegerValueField(.keyboardEventKeycode)) != nil { return nil }
        if type == .leftMouseDown || type == .rightMouseDown || type == .otherMouseDown || type == .keyDown { cancelScroll() }
        if type == .otherMouseDown, preferences.mouseEnabled {
            let button = event.getIntegerValueField(.mouseEventButtonNumber)
            if let action = preferences.action(button: button, flags: event.flags), perform(action) {
                capturedButtons.insert(button); onAction?(action.title); return nil
            }
        }
        if type == .keyDown, preferences.spacesEnabled, preferences.keyboardSpaces,
           let right = spaceShortcutDirection(event), spaces.request(right: right) {
            capturedKeys.insert(event.getIntegerValueField(.keyboardEventKeycode)); return nil
        }
        return pass
    }

    private func resumeAfterInterruption() {
        guard active, let tap else { return }
        // Releases may have been missed while the tap was off. Forget what was
        // held so a later release is never swallowed.
        cancelScroll()
        capturedButtons.removeAll(); capturedKeys.removeAll();
        if recovery.shouldResume(at: ProcessInfo.processInfo.systemUptime) {
            CGEvent.tapEnable(tap: tap, enable: true)
            if CGEvent.tapIsEnabled(tap: tap) { onAction?("Mouse input resumed after a macOS interruption."); return }
        }
        // Pass through on failure; don't leave an input filter in an unknown state.
        stop(); onFailure?("Input paused by macOS. Resume when you’re ready.")
    }

    @discardableResult func perform(_ action: MouseAction) -> Bool {
        switch action {
        case .native: return false
        case .previousSpace, .nextSpace:
            if preferences.spacesEnabled, spaces.request(right: action == .nextSpace) { return true }
            return postSymbolic(action == .nextSpace ? 81 : 79)
        case .missionControl:
            if postSymbolic(32) { return true }
            return NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Mission Control.app"))
        case .back, .forward:
            guard NavigationKeys.supported(by: NSWorkspace.shared.frontmostApplication?.bundleIdentifier) else { return false }
            return postKey(action == .back ? 33 : 30, flags: .maskCommand)
        case .copy: return postKey(8, flags: .maskCommand)
        case .paste: return postKey(9, flags: .maskCommand)
        }
    }

    func postSymbolic(_ identifier: UInt32) -> Bool {
        var equivalent: UInt16 = 0, key: UInt16 = 0
        var flags: UInt32 = 0
        guard getSymbolicHotKeyValue(identifier, &equivalent, &key, &flags) == 0, key != UInt16.max else { return false }
        return postKey(key, flags: CGEventFlags(rawValue: UInt64(flags)))
    }
    func postKey(_ code: UInt16, flags: CGEventFlags) -> Bool {
        guard let down = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: true),
              let up = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: false) else { return false }
        for event in [down, up] {
            event.flags = flags
            event.setIntegerValueField(.eventSourceUserData, value: spaceSnapEventTag)
            event.post(tap: .cgSessionEventTap)
        }
        return true
    }

    private func handleScroll(_ event: CGEvent) -> Bool {
        guard preferences.scrollEnabled else { return false }
        // Pixel/gesture devices, including trackpads and many high-resolution wheels, keep native handling.
        guard event.getIntegerValueField(.scrollWheelEventIsContinuous) == 0,
              event.getIntegerValueField(.scrollWheelEventScrollPhase) == 0,
              event.getIntegerValueField(.scrollWheelEventMomentumPhase) == 0 else { cancelScroll(); return false }
        // Keep modifier-based zoom and special app gestures native.
        guard event.flags.intersection([.maskCommand, .maskControl, .maskAlternate]) == [] else { cancelScroll(); return false }
        if !preferences.smoothScroll {
            let axes: [(CGEventField, CGEventField, CGEventField, Bool)] = [
                (.scrollWheelEventDeltaAxis1, .scrollWheelEventFixedPtDeltaAxis1, .scrollWheelEventPointDeltaAxis1, preferences.reverseVertical),
                (.scrollWheelEventDeltaAxis2, .scrollWheelEventFixedPtDeltaAxis2, .scrollWheelEventPointDeltaAxis2, preferences.reverseHorizontal)
            ]
            for (line, fixed, point, reverse) in axes {
                let scale = preferences.scrollSpeed * (reverse ? -1 : 1)
                for field in [line, point] { event.setIntegerValueField(field, value: Int64((Double(event.getIntegerValueField(field)) * scale).rounded())) }
                event.setDoubleValueField(fixed, value: event.getDoubleValueField(fixed) * scale)
            }
            return false
        }
        let now = ProcessInfo.processInfo.systemUptime
        let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier ?? 0
        if scrollStarted && ((!targetBounds.isNull && !targetBounds.contains(event.location)) || hypot(event.location.x - anchorPoint.x, event.location.y - anchorPoint.y) > 100 || scrollFlags != event.flags || pid != scrollPID) { cancelScroll() }
        if scrollLink == nil {
            anchorPoint = event.location
            targetBounds = .null
        }
        scrollPoint = event.location; scrollFlags = event.flags; scrollPID = pid
        func sign(_ line: CGEventField, _ point: CGEventField) -> Double {
            let value = event.getDoubleValueField(line)
            return value != 0 ? value : event.getDoubleValueField(point)
        }
        let x = accelerationX.distance(sign: sign(.scrollWheelEventDeltaAxis2, .scrollWheelEventPointDeltaAxis2), time: now, speed: preferences.scrollSpeed) * (preferences.reverseHorizontal ? -1 : 1)
        let y = accelerationY.distance(sign: sign(.scrollWheelEventDeltaAxis1, .scrollWheelEventPointDeltaAxis1), time: now, speed: preferences.scrollSpeed) * (preferences.reverseVertical ? -1 : 1)
        scroll.add(x: x, y: y); lastWheel = now
        // An incoming notch must still move if the display clock has stalled.
        if scrollLink == nil || now - lastTick >= 1.0 / 60 {
            tickScroll(seconds: scrollLink == nil ? 1.0 / 120 : min(0.05, now - lastTick))
            lastTick = now
        }
        if scrollLink == nil {
            let screen = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main
            guard let screen else { cancelScroll(); return false }
            let link = screen.displayLink(target: self, selector: #selector(advanceScroll))
            scrollLink = link; link.add(to: .main, forMode: .common)
            let fallback = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    if ProcessInfo.processInfo.systemUptime - self.lastTick >= 1.0 / 30 { self.advanceScroll() }
                }
            }
            scrollFallback = fallback
            RunLoop.main.add(fallback, forMode: .common)
        }
        return true
    }

    @objc private func advanceScroll() {
        let now = ProcessInfo.processInfo.systemUptime
        if targetBounds.isNull {
            let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
            targetBounds = windows.compactMap { info -> CGRect? in
                guard (info[kCGWindowLayer as String] as? Int) == 0,
                      let bounds = info[kCGWindowBounds as String] as? [String: Any],
                      let rect = CGRect(dictionaryRepresentation: bounds as CFDictionary), rect.contains(anchorPoint) else { return nil }
                return rect
            }.first ?? CGRect(x: anchorPoint.x - 100, y: anchorPoint.y - 100, width: 200, height: 200)
        }
        guard let point = CGEvent(source: nil)?.location,
              targetBounds.contains(point),
              hypot(point.x - anchorPoint.x, point.y - anchorPoint.y) <= 100,
              NSWorkspace.shared.frontmostApplication?.processIdentifier == scrollPID else { cancelScroll(); return }
        scrollPoint = point
        tickScroll(seconds: min(0.05, now - lastTick)); lastTick = now
        if scroll.isEmpty && now - lastWheel > 0.08 { cancelScroll() }
    }
    private func tickScroll(seconds: Double) {
        let movement = scroll.step(seconds: seconds, response: preferences.smoothness)
        residualX += movement.x; residualY += movement.y
        let dx = Int32(residualX.rounded()), dy = Int32(residualY.rounded())
        residualX -= Double(dx); residualY -= Double(dy)
        guard dx != 0 || dy != 0 else { return }
        postScroll(x: dx, y: dy, phase: scrollStarted ? 2 : 1)
        scrollStarted = true
    }
    private func postScroll(x: Int32, y: Int32, phase: Int64) {
        guard let event = CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 2, wheel1: y, wheel2: x, wheel3: 0) else { return }
        event.location = scrollPoint; event.flags = scrollFlags
        event.setIntegerValueField(.eventSourceUserData, value: spaceSnapEventTag)
        event.setIntegerValueField(.scrollWheelEventScrollPhase, value: phase)
        event.post(tap: .cgSessionEventTap)
    }
    func cancelScroll() {
        if scrollStarted { postScroll(x: 0, y: 0, phase: 4) }
        scrollLink?.invalidate(); scrollLink = nil; accelerationX.reset(); accelerationY.reset(); scroll.reset(); scrollStarted = false
        scrollFallback?.invalidate(); scrollFallback = nil
        targetBounds = .null
        residualX = 0; residualY = 0
    }
}

private let inputCallback: CGEventTapCallBack = { _, type, event, context in
    guard let context else { return Unmanaged.passUnretained(event) }
    return MainActor.assumeIsolated {
        Unmanaged<InputController>.fromOpaque(context).takeUnretainedValue().handle(type, event)
    }
}
