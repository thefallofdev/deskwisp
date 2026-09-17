import Cocoa

func runSelfTests() -> Never {
    var valid = true
    for right in [false, true] {
        guard let events = preparedSwitch(right: right), events.count == 6 else { valid = false; continue }
        let positive = right != UserDefaults.standard.bool(forKey: "ReverseDirection")
        for (offset, phase) in [(0, Int64(1)), (2, 2), (4, 4)] {
            valid = valid && events[offset].getIntegerValueField(fieldGesturePhase) == phase
            valid = valid && events[offset].getIntegerValueField(.eventSourceUserData) == spaceSnapEventTag
            valid = valid && ((events[offset].getDoubleValueField(fieldSwipeProgress) > 0) == positive)
        }
    }
    for (phase, length) in [(GesturePhase.began, 68), (.changed, 68), (.ended, 96)] {
        valid = valid && makeAugmentedDockEvent(phase, right: true).map { generateIOHIDPayload($0).count == length } == true
    }
    for identifier in [UInt32(28), 29, 30, 31, 32, 79, 81] {
        var equivalent: UInt16 = 0, key: UInt16 = 0
        var flags: UInt32 = 0
        let result = getSymbolicHotKeyValue(identifier, &equivalent, &key, &flags)
        print("System action \(identifier): result \(result), key \(key), modifiers \(flags)")
    }
    print(valid ? "PASS: Space gesture sequence, directions, event tags, macOS 27 payload lengths. No input events posted." : "FAIL: Space gesture regression check.")
    exit(valid ? 0 : 1)
}
