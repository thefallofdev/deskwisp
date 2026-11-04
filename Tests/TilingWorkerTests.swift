import Testing
import Foundation
#if SWIFT_PACKAGE
@testable import DeskWispCore
#endif

@Test func cancelledTilingTransactionExitsBeforeAccessChecksOrFrameChanges() async {
    let token = TilingCancellationToken()
    token.cancel()
    let worker = TilingAXWorker()
    let result = await worker.place([], learned: [:], screenSizes: [], token: token)
    #expect(!result.succeeded)
    #expect(result.originals.isEmpty)
    #expect(result.refused.isEmpty)
    #expect(result.message.contains("cancelled"))
}

@Test func tilingCancellationRemainsSetAcrossConcurrentReaders() async {
    let token = TilingCancellationToken()
    await withTaskGroup(of: Void.self) { group in
        for _ in 0..<16 { group.addTask { token.cancel(); #expect(token.isCancelled) } }
    }
    #expect(token.isCancelled)
}

@Test func delayedCancellationCannotOverwriteExplicitUndoOrANewerPlacement() {
    var policy = TilingMutationPolicy()
    _ = policy.beginMutation() // First successful placement captured the original 100 pt position.
    let pendingPlacement = policy.beginMutation() // Worker finished a subsequent move from 400 to 500.
    var position = 500
    _ = policy.beginMutation() // Explicit Undo restores 100 before the suspended wrapper resumes.
    position = 100
    if policy.mayRollback(pendingPlacement) { position = 400 }
    #expect(position == 100)
    let newerPlacement = policy.beginMutation()
    #expect(!policy.mayRollback(pendingPlacement))
    #expect(policy.mayRollback(newerPlacement))

    // The opposite queue order is safe too: cancellation first, then Undo.
    var reverse = TilingMutationPolicy()
    let transaction = reverse.beginMutation()
    position = 500
    if reverse.mayRollback(transaction) { position = 400; _ = reverse.beginMutation() }
    _ = reverse.beginMutation(); position = 100
    #expect(position == 100 && !reverse.mayRollback(transaction))
}

@Test func cancellationRollbackLeavesAWindowMovedByTheUserAlone() {
    let command = CGRect(x: 400, y: 100, width: 700, height: 600)
    #expect(TilingMutationPolicy.frameIsUnchanged(command, lastCommanded: command))
    let userMoved = command.offsetBy(dx: 60, dy: -30)
    #expect(!TilingMutationPolicy.frameIsUnchanged(userMoved, lastCommanded: command))
    let userResized = CGRect(x: 400, y: 100, width: 800, height: 650)
    #expect(!TilingMutationPolicy.frameIsUnchanged(userResized, lastCommanded: command))
    #expect(!TilingMutationPolicy.frameIsUnchanged(command, lastCommanded: nil))
}

@Test func frameVerificationAllowsDelayedWindowGeometryToReachItsTile() {
    let target = CGRect(x: 1928, y: 28, width: 948, height: 1024)
    var settlement = TilingFrameSettlement(target: target)
    let old = CGRect(x: 2050, y: 200, width: 1300, height: 800)
    let resizing = CGRect(x: 2050, y: 200, width: 948, height: 1024)
    #expect(settlement.observe(old, elapsed: 0) == .pending)
    #expect(settlement.observe(old, elapsed: 0.04) == .pending)
    #expect(settlement.observe(resizing, elapsed: 0.09) == .pending)
    #expect(settlement.observe(target, elapsed: 0.16) == .matched)
    #expect(settlement.latest == target)
}

@Test func aStableConstraintIsConfirmedOnlyAfterTheWholeSettlingDeadline() {
    let target = CGRect(x: 8, y: 28, width: 500, height: 900)
    let constrained = CGRect(x: 8, y: 28, width: 650, height: 900)
    var settlement = TilingFrameSettlement(target: target)
    for elapsed in [0.0, 0.04, 0.10, 0.18, 0.25] {
        #expect(settlement.observe(constrained, elapsed: elapsed) == .pending)
    }
    #expect(settlement.observe(constrained, elapsed: 0.30) == .stableMismatch)
    #expect(settlement.latest == constrained)
}

@Test func changingOrUnavailableFramesNeverBecomeLearnedMinimumEvidence() {
    let target = CGRect(x: 8, y: 28, width: 500, height: 900)
    var settlement = TilingFrameSettlement(target: target)
    #expect(settlement.observe(CGRect(x: 8, y: 28, width: 1000, height: 900), elapsed: 0) == .pending)
    #expect(settlement.observe(CGRect(x: 8, y: 28, width: 900, height: 900), elapsed: 0.10) == .pending)
    #expect(settlement.observe(CGRect(x: 8, y: 28, width: 800, height: 900), elapsed: 0.20) == .pending)
    #expect(settlement.observe(CGRect(x: 8, y: 28, width: 700, height: 900), elapsed: 0.30) == .unconfirmed)
    var unavailable = TilingFrameSettlement(target: target)
    #expect(unavailable.observe(nil, elapsed: 0.30) == .unconfirmed)
    var onlyOneRead = TilingFrameSettlement(target: target)
    #expect(onlyOneRead.observe(CGRect(x: 8, y: 28, width: 700, height: 900), elapsed: 0.31) == .unconfirmed)
    // Reaching the deadline without another real AX observation cannot invent
    // an extra stable sample to turn a transient response into a size limit.
    var onlyTwoReads = TilingFrameSettlement(target: target)
    #expect(onlyTwoReads.observe(CGRect(x: 8, y: 28, width: 700, height: 900), elapsed: 0) == .pending)
    #expect(onlyTwoReads.observe(CGRect(x: 8, y: 28, width: 700, height: 900), elapsed: 0.10) == .pending)
    #expect(onlyTwoReads.finish(elapsed: 0.30) == .unconfirmed)
}

@Test func alreadyCorrectGeometryNeedsNoSettlingDelay() {
    let target = CGRect(x: -1900, y: -900, width: 700, height: 900)
    var settlement = TilingFrameSettlement(target: target)
    #expect(settlement.observe(target, elapsed: 0) == .matched)
}

@Test func enhancedUILeaseRestoresOnlyTheKnownOriginalEnabledState() {
    var enabled = TilingEnhancedUILeasePolicy(originalValue: true)
    #expect(enabled.suppressionValue() == false)
    #expect(enabled.suppressionValue() == nil)
    #expect(enabled.restorationValue() == true)
    #expect(enabled.restorationValue() == nil)
    for original in [Optional(false), nil] {
        var untouched = TilingEnhancedUILeasePolicy(originalValue: original)
        #expect(untouched.suppressionValue() == nil)
        #expect(untouched.restorationValue() == nil)
    }
    var notStarted = TilingEnhancedUILeasePolicy(originalValue: true)
    #expect(notStarted.restorationValue() == nil)
}

@Test func enhancedUILeaseCleanupRunsForCancellationAndUnconfirmedDisableErrors() {
    enum TransactionExit: CaseIterable { case success, cancellation, failedMessage }
    enum SimulatedError: Error { case unconfirmedDisable }
    for exit in TransactionExit.allCases {
        var writes: [Bool] = []
        var policy = TilingEnhancedUILeasePolicy(originalValue: true)
        func transaction() throws {
            defer { if let original = policy.restorationValue() { writes.append(original) } }
            if let temporary = policy.suppressionValue() { writes.append(temporary) }
            // A failed AX message may already have reached the target app.
            // Cleanup must restore true regardless of the disable result.
            if exit == .failedMessage { throw SimulatedError.unconfirmedDisable }
            if exit == .cancellation { return }
        }
        try? transaction()
        #expect(writes == [false, true])
    }
}
