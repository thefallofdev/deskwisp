import Cocoa
import ApplicationServices

@MainActor final class SpaceSwitcher {
    var onUpdate: ((String) -> Void)?
    private var timer: Timer?
    private var pending: [(Bool, String?)] = []
    private var health = SpaceSwitchHealth()
    var busy: Bool { timer != nil }
    var resting: Bool { !health.allows(at: ProcessInfo.processInfo.systemUptime) }

    @discardableResult func request(right: Bool) -> Bool {
        guard operatingSystemMajor() == 27, AXIsProcessTrusted(), health.allows(at: ProcessInfo.processInfo.systemUptime),
              let info = spaceInfo() else { return false }
        if busy {
            if pending.count < 4 { pending.append((right, info.display)) }
            return true
        }
        let next = info.currentIndex + (right ? 1 : -1)
        guard info.ids.indices.contains(next) else { return true }
        guard let events = preparedSwitch(right: right) else { return false }
        let target = info.ids[next], origin = info.ids[info.currentIndex]
        let display = info.display
        let start = ProcessInfo.processInfo.systemUptime
        events.forEach { $0.post(tap: .cgSessionEventTap) }
        timer = Timer(timeInterval: 0.01, repeats: true) { [weak self] timer in
            MainActor.assumeIsolated {
                guard let self else { timer.invalidate(); return }
                let elapsed = ProcessInfo.processInfo.systemUptime - start
                if let current = spaceInfo(displayUUID: display), current.ids[current.currentIndex] == target {
                    timer.invalidate(); self.timer = nil; self.health.confirmed()
                    self.onUpdate?("Space change confirmed in \(Int(elapsed * 1000)) ms")
                    if !self.pending.isEmpty {
                        let (direction, expectedDisplay) = self.pending.removeFirst()
                        if spaceInfo()?.display == expectedDisplay { self.request(right: direction) }
                        else { self.pending.removeAll() }
                    }
                } else if elapsed > 1.2 {
                    self.stop()
                    // Arriving on some other Space is the user's own change.
                    if let current = spaceInfo(displayUUID: display), current.ids[current.currentIndex] != origin { return }
                    let resting = self.health.missed(at: ProcessInfo.processInfo.systemUptime)
                    self.onUpdate?(resting ? "Instant Spaces is resting for a moment. The normal macOS switch is used until then."
                                           : "macOS did not confirm that Space change. The next press tries again.")
                }
            }
        }
        if let timer { RunLoop.main.add(timer, forMode: .common) }
        return true
    }
    func stop() { timer?.invalidate(); timer = nil; pending.removeAll() }
    func reset() { stop(); health.reset() }
}
