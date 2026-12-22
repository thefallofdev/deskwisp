import Testing
import Cocoa
#if SWIFT_PACKAGE
@testable import DeskWispCore
#endif

@Test func configuredMouseActionsRespectExactModifiers() {
    let preferences = Preferences()
    #expect(preferences.action(button: 3, flags: .maskCommand) == .previousSpace)
    #expect(preferences.action(button: 4, flags: .maskCommand) == .nextSpace)
    #expect(preferences.action(button: 2, flags: .maskCommand) == .missionControl)
    #expect(preferences.action(button: 3, flags: []) == .back)
    #expect(preferences.action(button: 4, flags: []) == .forward)
    #expect(preferences.action(button: 2, flags: []) == nil)
    #expect(preferences.action(button: 0, flags: .maskCommand) == nil)
    #expect(preferences.action(button: 3, flags: [.maskCommand, .maskShift]) == nil)
    #expect(preferences.action(button: 3, flags: [.maskCommand, .maskAlphaShift]) == .previousSpace)
}

@Test(arguments: [1.0 / 60, 1.0 / 120, 1.0 / 144])
func smoothWheelConservesDistance(at interval: Double) {
    var integrator = ScrollIntegrator()
    integrator.add(x: 46, y: -120)
    var totalX = 0.0, totalY = 0.0
    for _ in 0..<200 {
        let step = integrator.step(seconds: interval, response: 0.06)
        totalX += step.x; totalY += step.y
    }
    #expect(abs(totalX - 46) < 0.01)
    #expect(abs(totalY + 120) < 0.01)
    #expect(integrator.isEmpty)
}

@Test func reversalDiscardsOppositeTailAndCancelResets() {
    var integrator = ScrollIntegrator()
    integrator.add(x: 0, y: 120)
    _ = integrator.step(seconds: 0.01, response: 0.08)
    integrator.add(x: 0, y: -24)
    #expect(integrator.step(seconds: 0.01, response: 0.08).y < 0)
    integrator.reset()
    #expect(integrator.isEmpty)
}

@Test func corruptedSettingsCannotCapturePrimaryButtons() throws {
    var preferences = Preferences()
    preferences.bindings[0].button = 1
    preferences.scrollSpeed = 300
    preferences.smoothness = .nan
    preferences.tileGap = -10
    let validated = preferences.validated
    #expect(validated.action(button: 0, flags: .maskCommand) == nil)
    #expect(validated.scrollSpeed == 3)
    #expect(validated.smoothness.isFinite)
    #expect(validated.tileGap == 0)
    let encoded = try JSONEncoder().encode(validated)
    #expect(try JSONDecoder().decode(Preferences.self, from: encoded) == validated)
}

@Test func fasterWheelTravelIsBoundedAndReversalResetsAcceleration() {
    var wheel = WheelAcceleration()
    let first = wheel.distance(sign: 1, time: 1, speed: 1)
    var fast = first
    for i in 1...12 { fast = wheel.distance(sign: 1, time: 1 + Double(i) * 0.02, speed: 1) }
    #expect(fast > first * 1.5)
    #expect(fast <= 190)
    #expect(wheel.distance(sign: -1, time: 1.25, speed: 1) == -first)
    #expect(wheel.distance(sign: -1, time: 5, speed: 1) == -first)
}

@Test func frequentWheelEventsBlendWithoutOvershoot() {
    var smoother = ScrollIntegrator()
    var delivered = 0.0
    for tick in 0..<200 {
        if tick < 30 && tick % 3 == 0 { smoother.add(x: 0, y: 90) }
        let delta = smoother.step(seconds: 1.0 / 120, response: 0.065).y
        #expect(delta >= 0)
        delivered += delta
        #expect(delivered <= 900.01)
    }
    #expect(abs(delivered - 900) < 0.05)
}

@Test func settingsMigrationKeepsBindingsButUsesNewScrollDefaults() throws {
    let defaults = MemoryDefaults()
    var previous = Preferences()
    previous.scrollSpeed = 0.3; previous.smoothness = 0.025
    previous.reverseVertical = true; previous.bindings[0].action = .copy
    defaults.set(try JSONEncoder().encode(previous), forKey: "Preferences.v1")
    let migrated = Preferences.load(from: defaults)
    #expect(migrated.scrollSpeed == 1)
    #expect(migrated.smoothness == 0.065)
    #expect(migrated.reverseVertical)
    #expect(migrated.bindings[0].action == .copy)
    defaults.set(try JSONEncoder().encode(previous), forKey: Preferences.key)
    #expect(Preferences.load(from: defaults) == previous)
}

@Test func aWindowBelongsToTheDisplayHoldingMostOfIt() {
    let left = CGRect(x: -1920, y: 0, width: 1920, height: 1080)
    let right = CGRect(x: 0, y: 0, width: 1920, height: 1080)
    let crossing = CGRect(x: -300, y: 100, width: 1000, height: 500)
    #expect(!LayoutDetection.belongs(crossing, to: left, allScreens: [left, right]))
    #expect(LayoutDetection.belongs(crossing, to: right, allScreens: [left, right]))
}
