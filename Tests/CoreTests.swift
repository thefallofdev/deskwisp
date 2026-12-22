import Testing
import Cocoa
#if SWIFT_PACKAGE
@testable import DeskWispCore
#endif

@Test func screenshotDefaultsSeparateCopyFromEditableFiles() {
    var settings = ScreenshotPreferences()
    #expect(settings.binding(code: 21, flags: [.maskCommand, .maskShift]) == nil)
    settings.enabled = true
    let region = settings.binding(code: 21, flags: [.maskCommand, .maskShift])
    let screen = settings.binding(code: 20, flags: [.maskCommand, .maskShift])
    #expect(region?.kind == .region)
    #expect(region?.output == .clipboard)
    #expect(screen?.kind == .screen)
    #expect(screen?.output == .file)
    #expect(region?.kind.symbolicID(for: .clipboard) == 31)
    #expect(screen?.kind.symbolicID(for: .file) == 28)
    #expect(settings.binding(code: 21, flags: [.maskCommand, .maskShift, .maskControl]) == nil)
    #expect(settings.binding(code: 21, flags: [.maskCommand, .maskShift, .maskAlternate]) == nil)
    #expect(settings.binding(code: 21, flags: [.maskCommand, .maskShift, .maskAlphaShift]) == region)
    #expect(settings.binding(code: 23, flags: [.maskCommand, .maskShift]) == nil)
}

@Test func screenshotCustomizationRejectsDuplicateAndReservedShortcuts() {
    var settings = ScreenshotPreferences(enabled: true)
    settings.bindings[0].shortcut = .init(modifiers: .controlOption, digit: 6)
    #expect(settings.problem == nil)
    #expect(settings.binding(code: 22, flags: [.maskControl, .maskAlternate])?.kind == .region)
    #expect(settings.binding(code: 21, flags: [.maskCommand, .maskShift]) == nil)
    settings.bindings[1].shortcut = settings.bindings[0].shortcut
    #expect(settings.problem != nil)
    #expect(settings.binding(code: 22, flags: [.maskControl, .maskAlternate]) == nil)
    settings = .init(enabled: true)
    settings.bindings[0].shortcut.digit = 5
    #expect(settings.problem != nil)
    settings.bindings[0].shortcut.digit = -1
    #expect(settings.problem != nil)
    settings.bindings[0].shortcut.digit = 100
    #expect(settings.problem != nil)
    settings.bindings = [settings.bindings[1], settings.bindings[1]]
    #expect(settings.problem != nil)
}

@Test func screenshotPreferencesMigrateWithoutChangingMouseSettings() throws {
    let suite = "DeskWisp.ScreenshotTests.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let mouse = try JSONEncoder().encode(Preferences())
    defaults.set(mouse, forKey: Preferences.key)
    #expect(ScreenshotPreferences.load(from: defaults) == ScreenshotPreferences())
    var saved = ScreenshotPreferences(enabled: true)
    saved.bindings[1].output = .clipboard
    defaults.set(try JSONEncoder().encode(saved), forKey: ScreenshotPreferences.key)
    #expect(ScreenshotPreferences.load(from: defaults) == saved)
    #expect(defaults.data(forKey: Preferences.key) == mouse)
    saved.bindings = []
    defaults.set(try JSONEncoder().encode(saved), forKey: ScreenshotPreferences.key)
    #expect(!ScreenshotPreferences.load(from: defaults).enabled)
}

@Test func screenshotRestorePreservesMissingAndExplicitSystemSettings() throws {
    for snapshot in [ScreenshotSystemSnapshot(target: nil, thumbnail: nil), .init(target: "clipboard", thumbnail: false), .init(target: "file", thumbnail: true)] {
        let data = try JSONEncoder().encode(snapshot)
        #expect(try JSONDecoder().decode(ScreenshotSystemSnapshot.self, from: data) == snapshot)
    }
    #expect(ScreenshotSystemSnapshot(target: nil, thumbnail: nil).filePreviewsReady)
    #expect(!ScreenshotSystemSnapshot(target: "clipboard", thumbnail: false).filePreviewsReady)
    #expect(!ScreenshotSystemSnapshot(target: "file", thumbnail: false).filePreviewsReady)
    #expect(!ScreenshotSystemSnapshot(target: "file", thumbnail: true, screenshotTarget: "clipboard").filePreviewsReady)
    #expect(ScreenshotSystemSnapshot(target: "clipboard", thumbnail: true, screenshotTarget: "file").filePreviewsReady)
}

@Test func legacyScreenshotBackupPreservesThePreviouslyUntouchedDestination() throws {
    let legacy = try JSONDecoder().decode(ScreenshotSystemSnapshot.self, from: Data(#"{"target":"clipboard","thumbnail":false}"#.utf8))
    #expect(legacy.version == nil)
    let upgraded = legacy.upgradingLegacyBackup(currentScreenshotTarget: "clipboard")
    #expect(upgraded.target == "clipboard")
    #expect(upgraded.thumbnail == false)
    #expect(upgraded.screenshotTarget == "clipboard")
    #expect(upgraded.version == 2)
    #expect(upgraded.upgradingLegacyBackup(currentScreenshotTarget: "file") == upgraded)
    #expect(legacy.upgradingLegacyBackup(currentScreenshotTarget: nil).screenshotTarget == nil)
}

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

@Test(arguments: [2, 3, 4]) func layoutFramesRespectDisplayAndGaps(count: Int) {
    let display = CGRect(x: -1920, y: 75, width: 1920, height: 1055)
    let frames = TileGeometry.columns(in: display, count: count, gap: 12)
    #expect(frames.count == count)
    #expect(abs(frames[0].minX - display.minX - 12) < 0.001)
    #expect(abs(frames[count - 1].maxX - display.maxX + 12) < 0.001)
    for i in 1..<count {
        #expect(abs(frames[i].minX - frames[i - 1].maxX - 12) < 0.001)
        #expect(abs(frames[i].width - frames[0].width) < 0.001)
    }
}

@Test func singleWindowGapRespectsUsableDisplayAndRejectsImpossibleSizes() {
    let visible = CGRect(x: -1920, y: 60, width: 1920, height: 1020)
    let frame = SingleWindowGeometry.frame(in: visible, gap: 20)
    #expect(frame == CGRect(x: -1900, y: 80, width: 1880, height: 980))
    #expect(SingleWindowGeometry.frame(in: visible, gap: -1) == nil)
    #expect(SingleWindowGeometry.frame(in: visible, gap: .nan) == nil)
    #expect(SingleWindowGeometry.frame(in: CGRect(x: 0, y: 0, width: 120, height: 100), gap: 20) == nil)
}

@Test(arguments: LayoutStyle.allCases) func everyLayoutHasNonOverlappingSlots(style: LayoutStyle) {
    let display = CGRect(x: 0, y: 0, width: 1440, height: 860)
    for count in 2...6 {
        let frames = style.frames(in: display, count: count, gap: 16)
        for i in frames.indices {
            #expect(display.contains(frames[i]))
            for j in frames.indices where i != j { #expect(!frames[i].intersects(frames[j])) }
        }
    }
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

@Test func layoutPresetRoundTripsAssignmentsAndOrder() throws {
    var preset = LayoutPreset()
    preset.style = .focus
    preset.apps = ["/Applications/Example.app", nil, "/System/Applications/Notes.app", nil]
    #expect(try JSONDecoder().decode(LayoutPreset.self, from: JSONEncoder().encode(preset)) == preset)
}

@Test func detectsStackOnLeftAndFocusOnRightDespiteUnevenMargins() {
    let screen = CGRect(x: 0, y: 0, width: 1920, height: 1050)
    let windows = [CGRect(x: 870, y: 45, width: 1030, height: 980),
                   CGRect(x: 10, y: 535, width: 845, height: 490),
                   CGRect(x: 10, y: 15, width: 835, height: 505)]
    let match = LayoutDetection.match(windows, in: screen)
    #expect(match?.style == .focusRight)
    #expect(match?.order == [1, 2, 0])
    #expect(abs((match?.split ?? 0) - 0.55) < 0.03)
    #expect((match?.error ?? 1) < 0.01)
}

@Test func detectsEachTemplateAndWindowOrder() {
    let display = CGRect(x: -1920, y: -200, width: 1920, height: 1080)
    for style in LayoutStyle.allCases {
        let frames = style.frames(in: display, count: 4, gap: 12, split: 0.6)
        let order = [2, 0, 3, 1]
        let result = LayoutDetection.match(order.map { frames[$0] }, in: display)
        #expect(result?.style == style)
        #expect(result?.order == [1, 3, 0, 2])
    }
}

@Test func monitorOwnershipUsesLargestIntersectionAndOcclusionUsesUnion() {
    let left = CGRect(x: -1920, y: 0, width: 1920, height: 1080)
    let right = CGRect(x: 0, y: 0, width: 1920, height: 1080)
    let crossing = CGRect(x: -300, y: 100, width: 1000, height: 500)
    #expect(!LayoutDetection.belongs(crossing, to: left, allScreens: [left, right]))
    #expect(LayoutDetection.belongs(crossing, to: right, allScreens: [left, right]))
    let square = CGRect(x: 0, y: 0, width: 100, height: 100)
    let cover = CGRect(x: 0, y: 0, width: 50, height: 100)
    #expect(abs(LayoutDetection.visibleFraction(square, behind: [cover, cover]) - 0.5) < 0.001)
    #expect(LayoutDetection.visibleFraction(square, behind: [square]) == 0)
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

@Test func oldLayoutsRemainReadableAndRememberDisplay() throws {
    var layout = LayoutPreset()
    layout.displayID = "stable-display-uuid"
    layout.focusShare = 0.55
    #expect(try JSONDecoder().decode(LayoutPreset.self, from: JSONEncoder().encode(layout)) == layout)
    var object = try JSONSerialization.jsonObject(with: JSONEncoder().encode(layout)) as! [String: Any]
    object.removeValue(forKey: "displayID"); object.removeValue(forKey: "focusShare")
    let old = try JSONDecoder().decode(LayoutPreset.self, from: JSONSerialization.data(withJSONObject: object))
    #expect(old.displayID == nil)
    #expect(old.split == 0.5)
    #expect(old.restoreOnReconnect != true)
}

@Test func reconnectPreferenceRoundTripsWithoutOptingInOldLayouts() throws {
    var layout = LayoutPreset()
    layout.displayID = "external-monitor"
    layout.restoreOnReconnect = true
    let encoded = try JSONEncoder().encode(layout)
    #expect(try JSONDecoder().decode(LayoutPreset.self, from: encoded).restoreOnReconnect == true)
    var object = try JSONSerialization.jsonObject(with: encoded) as! [String: Any]
    object.removeValue(forKey: "restoreOnReconnect")
    let old = try JSONDecoder().decode(LayoutPreset.self, from: JSONSerialization.data(withJSONObject: object))
    #expect(old.restoreOnReconnect != true)
    #expect(old.displayID == "external-monitor")
}

private func candidate(_ id: UInt32, _ app: String, pid: Int32 = 100) -> WindowCandidate {
    WindowCandidate(reference: WindowReference(id: id, pid: pid), path: "/Applications/\(app).app")
}

@Test func gatherMatchesAssignedAppsAcrossTheVisibleDesktopsInSlotOrder() throws {
    let windows = [candidate(8, "Notes"), candidate(9, "Unassigned"), candidate(4, "Terminal"), candidate(6, "Calendar")]
    let apps = ["Terminal", "Calendar", "Notes"].map { Optional("/Applications/\($0).app") }
    #expect(try WindowSelection.resolve(apps, among: windows) == [windows[2].reference, windows[3].reference, windows[0].reference])
}

@Test func gatherPreflightsAllSlotsAndRejectsAmbiguousOrReusedWindows() {
    let apps = ["/Applications/Terminal.app", "/Applications/Notes.app"]
    let terminal = candidate(1, "Terminal"), notes = candidate(2, "Notes")
    #expect(throws: WindowSelection.Failure.missing("Notes")) { try WindowSelection.resolve(apps, among: [terminal]) }
    #expect(throws: WindowSelection.Failure.ambiguous("Notes")) { try WindowSelection.resolve(apps, among: [terminal, notes, candidate(3, "Notes")]) }
    #expect(throws: WindowSelection.Failure.missing("Notes")) { try WindowSelection.resolve([notes.path, notes.path], among: [notes]) }
    #expect(throws: WindowSelection.Failure.unassigned) { try WindowSelection.resolve([terminal.path, nil], among: [terminal]) }
}

@Test func rememberedWindowsKeepTheirIdentityAfterMovingMonitors() throws {
    let first = candidate(1, "Terminal"), second = candidate(2, "Terminal")
    #expect(try WindowSelection.resolve([first.path, second.path], among: [first, second], remembered: [second.reference, first.reference]) == [second.reference, first.reference])
    // One window left for one place is not a guess, even after a reopen.
    #expect(try WindowSelection.resolve([first.path], among: [second], remembered: [first.reference]) == [second.reference])
    let relaunched = candidate(1, "Terminal", pid: 200)
    #expect(try WindowSelection.resolve([first.path], among: [relaunched], remembered: [first.reference]) == [relaunched.reference])
    // A repeated identity never puts one window in two places.
    #expect(try WindowSelection.resolve([first.path, second.path], among: [first, second], remembered: [first.reference, first.reference]) == [first.reference, second.reference])
}

private func display(_ id: String, number: Int = 1, width: CGFloat = 1920) -> DisplayChoice {
    let frame = CGRect(x: 0, y: 0, width: width, height: 1080)
    return DisplayChoice(id: id, number: number, name: id, frame: frame, visibleFrame: frame)
}

@Test func reconnectWaitsForStableTopologyThenFiresOnlyOnce() {
    var tracker = DisplayReconnectTracker()
    let laptop = display("laptop"), external = display("external", number: 2)
    #expect(tracker.update([laptop, external], enabled: true, now: 0).isEmpty)
    #expect(tracker.update([laptop], enabled: true, now: 1).isEmpty)
    #expect(tracker.update([laptop, external], enabled: true, now: 2).isEmpty)
    #expect(tracker.update([laptop, external], enabled: true, now: 3.9).isEmpty)
    #expect(tracker.update([laptop, external], enabled: true, now: 4) == ["external"])
    #expect(tracker.update([laptop, external], enabled: true, now: 30).isEmpty)
}

@Test func resolutionAndRenumberingDoNotTriggerRestoreAndDockStormsSettle() {
    var tracker = DisplayReconnectTracker()
    let laptop = display("laptop"), external = display("external", number: 2)
    _ = tracker.update([laptop, external], enabled: true, now: 0)
    let resized = display("external", number: 3, width: 2560)
    #expect(tracker.update([resized, laptop], enabled: true, now: 1).isEmpty)
    #expect(tracker.update([resized, laptop], enabled: true, now: 3).isEmpty)
    _ = tracker.update([laptop], enabled: true, now: 4)
    _ = tracker.update([laptop, external], enabled: true, now: 5)
    _ = tracker.update([laptop, resized], enabled: true, now: 6)
    #expect(tracker.update([laptop, resized], enabled: true, now: 7).isEmpty)
    #expect(tracker.update([laptop, resized], enabled: true, now: 8) == ["external"])
}

@Test func pauseUndoAndDisconnectCancelPendingRestoration() {
    let laptop = display("laptop"), external = display("external", number: 2)
    var tracker = DisplayReconnectTracker()
    _ = tracker.update([laptop], enabled: true, now: 0)
    _ = tracker.update([laptop, external], enabled: true, now: 1)
    #expect(tracker.update([laptop], enabled: true, now: 2).isEmpty)
    #expect(tracker.update([laptop], enabled: true, now: 5).isEmpty)
    _ = tracker.update([laptop, external], enabled: false, now: 6)
    #expect(tracker.update([laptop, external], enabled: true, now: 10).isEmpty)
    _ = tracker.update([laptop], enabled: true, now: 11)
    _ = tracker.update([laptop, external], enabled: true, now: 12)
    tracker.cancelPending()
    #expect(tracker.update([laptop, external], enabled: true, now: 16).isEmpty)
}

@Test func dockWithMultipleMonitorsCollectsBothArrivals() {
    var tracker = DisplayReconnectTracker()
    let laptop = display("laptop"), left = display("left", number: 2), right = display("right", number: 3)
    _ = tracker.update([laptop], enabled: true, now: 0)
    _ = tracker.update([laptop, left], enabled: true, now: 1)
    _ = tracker.update([laptop, left, right], enabled: true, now: 2)
    #expect(tracker.update([laptop, left, right], enabled: true, now: 4) == ["left", "right"])
    #expect(tracker.update([laptop, left, right], enabled: true, now: 6).isEmpty)
}

@Test func automaticLayoutsCannotFightOverDisplaysOrApps() {
    var first = LayoutPreset(), second = LayoutPreset()
    first.displayID = "left"; second.displayID = "right"
    first.restoreOnReconnect = true; second.restoreOnReconnect = true
    #expect(AutomaticLayouts.conflicts(first, in: [first, second], connected: ["left", "right"]))
    #expect(!AutomaticLayouts.conflicts(first, in: [first, second], connected: ["left"]))
    second.apps = ["/Applications/Other.app", "/Applications/Another.app"]
    #expect(!AutomaticLayouts.conflicts(first, in: [first, second], connected: ["left", "right"]))
    second.displayID = "left"
    #expect(AutomaticLayouts.conflicts(first, in: [first, second], connected: ["left", "right"]))
    second.restoreOnReconnect = false
    #expect(!AutomaticLayouts.conflicts(first, in: [first, second], connected: ["left", "right"]))
}

@Test func settingsMigrationKeepsBindingsButUsesNewScrollDefaults() throws {
    let name = "DeskWispTests.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: name)!
    defer { defaults.removePersistentDomain(forName: name) }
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
