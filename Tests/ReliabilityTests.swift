import Foundation
import Testing
#if SWIFT_PACKAGE
@testable import DeskWispCore
#endif

private func reference(_ id: UInt32, pid: Int32 = 1) -> WindowReference { .init(id: id, pid: pid) }

// MARK: Input

@Test func briefTapInterruptionsResumeButRepeatedOnesStop() {
    var recovery = InputTapRecovery()
    let brief = (0..<InputTapRecovery.limit).map { recovery.shouldResume(at: Double($0)) }
    #expect(brief.allSatisfy { $0 })
    let repeated = recovery.shouldResume(at: 6)
    #expect(!repeated)
    // Old interruptions do not count against a tap that has been healthy.
    let later = recovery.shouldResume(at: 6 + InputTapRecovery.period * 2)
    #expect(later)
}

@Test func oneMissedSpaceChangeKeepsInstantSwitchingOn() {
    var health = SpaceSwitchHealth()
    let first = health.missed(at: 0), second = health.missed(at: 1)
    #expect(!first && !second && health.allows(at: 1))
    health.confirmed()
    let afterSuccess = [health.missed(at: 2), health.missed(at: 3)]
    #expect(afterSuccess == [false, false])
    let resting = health.missed(at: 4)
    #expect(resting && !health.allows(at: 5))
    #expect(health.allows(at: 4 + SpaceSwitchHealth.rest))
    // Still failing after the rest: rest again at once. A success clears it.
    let again = health.missed(at: 40)
    #expect(again && !health.allows(at: 41))
    health.confirmed()
    #expect(health.allows(at: 41))
}

@Test func backAndForwardOnlyReachAppsThatUseThemForHistory() {
    for app in ["com.apple.Safari", "net.imput.helium", "com.google.Chrome", "com.apple.finder", "com.google.Chrome.app.abc"] {
        #expect(NavigationKeys.supported(by: app))
    }
    for app in ["com.apple.dt.Xcode", "com.microsoft.VSCode", "com.mitchellh.ghostty", "com.apple.Terminal", "com.googlecode.iterm2", nil] {
        #expect(!NavigationKeys.supported(by: app))
    }
}

// MARK: Setup matching

private func window(_ id: UInt32, _ app: String, x: CGFloat) -> WindowCandidate {
    .init(reference: reference(id), path: "/Applications/\(app).app", frame: CGRect(x: x, y: 0, width: 500, height: 800))
}

@Test func reopenedAndDuplicateWindowsTakeTheNearestSavedPlace() throws {
    let left = window(21, "Chrome", x: 10), right = window(20, "Chrome", x: 900), path = left.path
    let targets = [left.frame!, right.frame!].map { $0.offsetBy(dx: 20, dy: 0) }
    #expect(try WindowSelection.resolve([path, path], among: [right, left], targets: targets) == [left.reference, right.reference])
    // A remembered window keeps its place even when another one is nearer.
    #expect(try WindowSelection.resolve([path, path], among: [left, right], remembered: [right.reference, reference(99)], targets: targets) == [right.reference, left.reference])
    // A spare window is left alone.
    let spare = window(5, "Chrome", x: 3000)
    #expect(try WindowSelection.resolve([path, path], among: [spare, right, left], targets: targets) == [left.reference, right.reference])
    #expect(throws: WindowSelection.Failure.missing("Chrome")) { try WindowSelection.resolve([path, path], among: [left], targets: targets) }
}

// MARK: Interrupted tiling

@Test func aClickResumesOnlyTheAutomaticPassItStopped() {
    var interruption = TilingPointerInterruption()
    interruption.pressed(running: true, applyingSetup: false, busy: true, queued: false)
    let resumed = interruption.released(), again = interruption.released()
    #expect(resumed && !again)
    for (running, setup, busy, queued) in [(false, false, true, true), (true, true, true, true), (true, false, false, false)] {
        interruption.pressed(running: running, applyingSetup: setup, busy: busy, queued: queued)
        let released = interruption.released()
        #expect(!released)
    }
    // A second press during the same pass keeps the request.
    interruption.pressed(running: true, applyingSetup: false, busy: false, queued: true)
    interruption.pressed(running: true, applyingSetup: false, busy: false, queued: false)
    let kept = interruption.released()
    #expect(kept)
}

// MARK: Undo

private func baseline(_ displays: [String: [UInt32]], desktop: String = "one") -> TilingUndoBaseline {
    .init(assignments: displays.mapValues { TilingAssignment(stacks: $0.map { [reference($0)] }) },
          desktops: displays.mapValues { _ in desktop }, settings: [:])
}

@Test func undoStepsReturnOneMoveAtATime() {
    var history = TilingUndoHistory<String>()
    let first = baseline(["a": [1, 2]]), second = baseline(["a": [2, 1]])
    history.record([reference(1): "start"], baseline: first, at: 0)
    history.record([reference(2): "start"], baseline: first, at: 5) // Same pass, slow display.
    history.record([reference(1): "middle"], baseline: second, at: 10)
    let visible: Set = [reference(1), reference(2)]
    let latest = history.take(visible: visible), earlier = history.take(visible: visible), none = history.take(visible: visible)
    #expect(latest?.items == [reference(1): "middle"] && latest?.baseline?.id == second.id)
    #expect(earlier?.items == [reference(1): "start", reference(2): "start"] && earlier?.baseline?.id == first.id)
    #expect(none == nil && history.isEmpty)
}

@Test func aSliderSweepIsOneUndoStepAndHistoryIsBounded() {
    var history = TilingUndoHistory<Int>()
    for tick in 0..<10 { history.record([reference(1): tick], baseline: baseline(["a": [1]]), at: Double(tick) * 0.3) }
    #expect(history.steps.count == 1 && history.steps[0].items == [reference(1): 0])
    history.record([:], baseline: nil, at: 50)
    #expect(history.steps.count == 1)
    for step in 0..<40 { history.record([reference(1): step], baseline: baseline(["a": [1]]), at: 100 + Double(step) * 5) }
    #expect(history.steps.count == TilingUndoHistory<Int>.limit)
}

@Test func undoLeavesStepsFromAnotherDesktopInPlace() {
    var history = TilingUndoHistory<Int>()
    history.record([reference(1): 1], baseline: baseline(["a": [1]]), at: 0)
    history.record([reference(2): 2], baseline: baseline(["a": [2]], desktop: "two"), at: 10)
    let here = history.take(visible: [reference(1)]), nothing = history.take(visible: [reference(1)])
    #expect(here?.items == [reference(1): 1])
    #expect(nothing == nil && history.steps.count == 1)
}

@Test func undoKeepsTilingOnlyWhereTheDeskWasAlreadyTiled() {
    let saved = baseline(["a": [1], "b": []])
    #expect(saved.arranged(["a", "b"], on: ["a": "one", "b": "one"]))
    #expect(!saved.arranged(["a", "c"], on: ["a": "one", "c": "one"]))
    #expect(!saved.arranged(["a"], on: ["a": "two"]))
}
