import Testing
import Cocoa
#if SWIFT_PACKAGE
@testable import DeskWispCore
#endif

private func eventWindow(_ id: UInt32, pid: Int32 = 100) -> WindowReference { WindowReference(id: id, pid: pid) }
private func eventSnapshot(_ windows: [WindowReference], display: String = "screen-A") -> TilingMembershipSnapshot {
    TilingMembershipSnapshot(windows: Dictionary(uniqueKeysWithValues: windows.map { ($0, display) }),
        workAreas: [display: CGRect(x: 0, y: 0, width: 1920, height: 1080)])
}

@Test func transientChromeStylePopupsNeverBecomeDocumentMembership() {
    let documents = eventSnapshot([eventWindow(1), eventWindow(2)])
    var membership = TilingMembershipTracker()
    membership.commit(documents, displays: ["screen-A"])
    let transientRoles: [(String, String?)] = [
        ("AXMenu", nil), ("AXSheet", nil), ("AXWindow", "AXDialog"),
        ("AXWindow", "AXSystemDialog"), ("AXWindow", "AXUnknown")
    ]
    for (role, subrole) in transientRoles {
        let standard = TilingWindowEventPolicy.standardWindow(role: role, subrole: subrole)
        #expect(standard == false)
        #expect(!TilingWindowEventPolicy.inspectCreation(isStandard: standard))
        #expect(!membership.needsReflow(documents))
    }
    // Unknown lifecycle metadata permits a read, but an unchanged document
    // snapshot has no authority to move, resize or present any document.
    #expect(TilingWindowEventPolicy.inspectCreation(isStandard: nil))
    #expect(!membership.needsReflow(documents))
    #expect(membership.snapshot == documents)
}

@Test func focusScanBeforeCreationNotificationCannotAcknowledgeAnUntiledDocument() {
    let before = eventSnapshot([eventWindow(1), eventWindow(2)])
    let newlyOpened = eventSnapshot([eventWindow(1), eventWindow(2), eventWindow(3)])
    var membership = TilingMembershipTracker()
    membership.commit(before, displays: ["screen-A"])
    #expect(TilingWindowEventPolicy.standardWindow(role: kAXWindowRole, subrole: kAXStandardWindowSubrole) == true)
    #expect(membership.needsReflow(newlyOpened)) // A focus/choices read discovered it first.
    #expect(membership.snapshot == before)
    #expect(membership.needsReflow(newlyOpened)) // Later AXWindowCreated still sees it as unhandled.
    membership.commit(newlyOpened, displays: ["screen-A"])
    #expect(!membership.needsReflow(newlyOpened))
}

@Test func documentOpenedDuringBusyPlacementSurvivesTheFinalReadOnlyScan() {
    let passWindows = eventSnapshot([eventWindow(1), eventWindow(2)])
    let tailScan = eventSnapshot([eventWindow(1), eventWindow(2), eventWindow(3)])
    var membership = TilingMembershipTracker()
    membership.commit(passWindows, displays: ["screen-A"])
    #expect(membership.needsReflow(tailScan))
    #expect(membership.snapshot == passWindows)
    #expect(membership.needsReflow(tailScan)) // Deferred membership check must still request a pass.
    membership.commit(tailScan, displays: ["screen-A"])
    #expect(!membership.needsReflow(tailScan))
}

@Test func aSelectedDisplayPassDoesNotConsumeChangesOnAnotherDisplay() {
    let a = eventWindow(1), b = eventWindow(2), newB = eventWindow(3)
    var initial = eventSnapshot([a])
    initial.windows[b] = "screen-B"
    initial.workAreas["screen-B"] = CGRect(x: 1920, y: 0, width: 1920, height: 1080)
    var observed = initial; observed.windows[newB] = "screen-B"
    var membership = TilingMembershipTracker()
    membership.commit(initial, displays: ["screen-A", "screen-B"])
    membership.commit(observed, displays: ["screen-A"])
    #expect(membership.snapshot == initial)
    #expect(membership.needsReflow(observed))
    membership.commit(observed, displays: ["screen-B"])
    #expect(!membership.needsReflow(observed))
}

@Test func normalCloseMinimizeRestoreAndDisplayGeometryStillRequestReflow() {
    let both = eventSnapshot([eventWindow(1), eventWindow(2)])
    let one = eventSnapshot([eventWindow(1)])
    var membership = TilingMembershipTracker()
    membership.commit(both, displays: ["screen-A"])
    #expect(membership.needsReflow(one)) // Close or minimize removes the visible candidate.
    membership.commit(one, displays: ["screen-A"])
    #expect(membership.needsReflow(both)) // Restore makes the same exact window available again.
    membership.commit(both, displays: ["screen-A"])
    var resized = both
    resized.workAreas["screen-A"] = CGRect(x: 0, y: 0, width: 1600, height: 1000)
    #expect(membership.needsReflow(resized))
    var replacement = both
    replacement.windows.removeValue(forKey: eventWindow(2))
    replacement.windows[eventWindow(2, pid: 200)] = "screen-A"
    #expect(membership.needsReflow(replacement))
}

@Test func documentPresentationStaysInertForPopupsAndOrdinarySingletons() {
    let a = eventWindow(1), b = eventWindow(2), c = eventWindow(3)
    #expect(TilingStackPresentation.frontsToRaise(previous: [[a], [b]], next: [[a], [b]]).isEmpty)
    #expect(TilingStackPresentation.frontsToRaise(previous: [[a], [b]], next: [[a], [b], [c]]).isEmpty)
    #expect(TilingStackPresentation.frontsToRaise(previous: [[a, b], [c]], next: [[c], [a, b]]).isEmpty)
    #expect(TilingStackPresentation.frontsToRaise(previous: [[a, b]], next: [[b]]) == [b])
    #expect(TilingStackPresentation.frontsToRaise(previous: [[a]], next: [[b, a]]) == [b])
}

@Test func aNativeStackFocusChangeIsNotRaisedAgainByTheNextReflow() {
    let a = eventWindow(1), b = eventWindow(2), c = eventWindow(3), d = eventWindow(4)
    let nativeFocus = TilingStackPresentation.recording(b, in: [[a, b], [c, d]])
    #expect(nativeFocus == [[b, a], [c, d]])
    #expect(TilingStackPresentation.frontsToRaise(previous: nativeFocus, next: [[b, a], [c, d]]).isEmpty)
    // A front moved into another stack still needs presentation over that
    // stack's existing members; recording one focus cannot acknowledge swaps.
    #expect(Set(TilingStackPresentation.frontsToRaise(previous: [[a, b], [c, d]], next: [[c, b], [a, d]])) == [a, c])
}

@Test func oldGeometryRepliesCannotFloatAWindowAfterItsLayoutChanged() {
    let old = CGRect(x: 8, y: 28, width: 900, height: 1000)
    let next = CGRect(x: 920, y: 28, width: 900, height: 1000)
    #expect(TilingWindowEventPolicy.acceptGeometryReply(captured: old, current: old, busy: false))
    #expect(!TilingWindowEventPolicy.acceptGeometryReply(captured: old, current: next, busy: false))
    #expect(!TilingWindowEventPolicy.acceptGeometryReply(captured: old, current: old, busy: true))
    #expect(!TilingWindowEventPolicy.acceptGeometryReply(captured: old, current: nil, busy: false))
}

@Test func aSpaceOrDisplayChangeQueuesBehindTheCancelledOldPass() {
    // cancelInFlight has invalidated the old token and cleared its queue, but
    // an AX transaction is still unwinding. The new context cannot be dropped.
    #expect(TilingReflowScheduling.forced(running: true, applyingSetup: false, busy: true, alreadyQueued: false) == .afterCurrentPass)
    // Once its defer clears busy, the preserved request starts under the new
    // token. Duplicate scheduled requests remain coalesced.
    #expect(TilingReflowScheduling.forced(running: true, applyingSetup: false, busy: false, alreadyQueued: false) == .dispatch)
    #expect(TilingReflowScheduling.forced(running: true, applyingSetup: false, busy: false, alreadyQueued: true) == .ignore)
    #expect(TilingReflowScheduling.forced(running: false, applyingSetup: false, busy: true, alreadyQueued: false) == .ignore)
    #expect(TilingReflowScheduling.forced(running: true, applyingSetup: true, busy: true, alreadyQueued: false) == .ignore)
}

@Test func aPartialReconnectScanCanReflowWithoutLosingTheReturningOrder() {
    let notes = eventWindow(1), terminal = eventWindow(2), calendar = eventWindow(3)
    let saved = TilingAssignment(stacks: [[notes], [calendar], [terminal]])
    var active = saved
    active.reconcile([notes, terminal], capacity: 3, active: nil, stackOverflow: true)
    #expect(active.stacks == [[notes], [terminal]])
    #expect(!Set(saved.windows).isSubset(of: Set(active.windows)))

    active = saved
    active.reconcile([notes, terminal, calendar], capacity: 3, active: nil, stackOverflow: true)
    #expect(active.stacks == [[notes], [calendar], [terminal]])
    #expect(Set(saved.windows).isSubset(of: Set(active.windows)))
}

private func eventDisplay(_ number: Int, workAreaHeight: CGFloat = 1040) -> DisplayChoice {
    let x = CGFloat(number - 1) * 1920
    return DisplayChoice(id: "screen-\(number)", number: number, name: "Display \(number)",
                         frame: CGRect(x: x, y: 0, width: 1920, height: 1080),
                         visibleFrame: CGRect(x: x, y: 0, width: 1920, height: workAreaHeight))
}

@Test func dockingWaitsForTheLastMonitorAndWorkAreaChange() throws {
    let builtIn = eventDisplay(1), firstExternal = eventDisplay(2), secondExternal = eventDisplay(3)
    var transition = TilingDisplayTransition(displays: [builtIn])
    let firstChanged = transition.observe([builtIn, firstExternal], now: 10)
    #expect(firstChanged)
    let firstDeadline = try #require(transition.settlesAt)

    let secondChanged = transition.observe([builtIn, firstExternal, secondExternal], now: 10.4)
    #expect(secondChanged)
    let secondDeadline = try #require(transition.settlesAt)
    #expect(secondDeadline > firstDeadline)
    let finishedAtFirstDeadline = transition.finish(now: firstDeadline)
    #expect(!finishedAtFirstDeadline)

    let settledDisplays = [builtIn, firstExternal, eventDisplay(3, workAreaHeight: 1010)]
    let workAreaChanged = transition.observe(settledDisplays, now: 10.9)
    #expect(workAreaChanged)
    let finalDeadline = try #require(transition.settlesAt)
    let duplicateChanged = transition.observe(settledDisplays, now: 11.3)
    #expect(!duplicateChanged)
    #expect(transition.settlesAt == finalDeadline)
    let finishedAtSecondDeadline = transition.finish(now: secondDeadline)
    #expect(!finishedAtSecondDeadline)
    let finishedAtFinalDeadline = transition.finish(now: finalDeadline)
    #expect(finishedAtFinalDeadline)
    #expect(transition.displays == settledDisplays)
    let finishedAgain = transition.finish(now: finalDeadline + 1)
    #expect(!finishedAgain)
}

@Test func wakeCanSettleAnUnchangedDisplayAndCancelClearsOnlyTheDeadline() throws {
    let displays = [eventDisplay(1)]
    var transition = TilingDisplayTransition(displays: displays)
    let unchanged = transition.observe(displays, now: 20)
    #expect(!unchanged)
    #expect(transition.settlesAt == nil)
    let woke = transition.observe(displays, now: 20, force: true)
    #expect(woke)
    let wakeDeadline = try #require(transition.settlesAt)
    let finishedEarly = transition.finish(now: 20.5)
    #expect(!finishedEarly)

    transition.cancel()
    #expect(transition.displays == displays)
    let finishedAfterCancel = transition.finish(now: wakeDeadline)
    #expect(!finishedAfterCancel)
    let changedAfterCancel = transition.observe(displays, now: 21)
    #expect(!changedAfterCancel)
    let wokeAgain = transition.observe(displays, now: 21, force: true)
    #expect(wokeAgain)
    let finishedSecondWake = transition.finish(now: 22)
    #expect(finishedSecondWake)
}
