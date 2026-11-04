import Testing
import Foundation
#if SWIFT_PACKAGE
@testable import DeskWispCore
#endif

@Test func aStickyTwelvePointShrinkRecoversThroughAnInteriorFrameAndTheExactTarget() throws {
    let before = CGRect(x: 953, y: -1050, width: 963, height: 1050)
    let target = CGRect(x: 959, y: -1044, width: 951, height: 1038)
    let stuck = CGRect(x: 959, y: -1044, width: 951, height: 1050)
    let intermediate = try #require(TilingShrinkRecovery.intermediateFrame(before: before, requested: target,
        actual: stuck, minimum: CGSize(width: 701, height: 80)))
    #expect(intermediate == CGRect(x: 959, y: -1044, width: 951, height: 974))
    #expect(target.contains(intermediate))
    var inward = TilingFrameSettlement(target: intermediate)
    #expect(inward.observe(intermediate, elapsed: 0) == .matched)
    var final = TilingFrameSettlement(target: target)
    #expect(final.observe(target, elapsed: 0) == .matched)
    // The final request grows the recovered axis, instead of repeating the
    // original small shrink at the display boundary.
    #expect(target.height > intermediate.height)
    #expect(TilingShrinkRecovery.intermediateFrame(before: before, requested: target,
        actual: target, minimum: CGSize(width: 701, height: 80)) == nil)
}

@Test func shrinkRecoveryChangesOnlyStuckAxesAndRespectsTheirKnownMinimums() throws {
    let before = CGRect(x: -1900, y: -1000, width: 1200, height: 1050)
    let target = CGRect(x: -1880, y: -980, width: 1100, height: 1038)
    let stuckHeight = CGRect(origin: target.origin, size: CGSize(width: 1100, height: 1050))
    let vertical = try #require(TilingShrinkRecovery.intermediateFrame(before: before, requested: target,
        actual: stuckHeight, minimum: CGSize(width: 1000, height: 1000)))
    #expect(vertical.origin == target.origin)
    #expect(vertical.width == target.width && vertical.height == 1000)
    #expect(target.contains(vertical))
    let bothStuck = CGRect(origin: target.origin, size: before.size)
    let both = try #require(TilingShrinkRecovery.intermediateFrame(before: before, requested: target,
        actual: bothStuck, minimum: CGSize(width: 1095, height: 80)))
    #expect(both.size == CGSize(width: 1095, height: 974))
    #expect(target.contains(both))
    let horizontal = try #require(TilingShrinkRecovery.intermediateFrame(before: before, requested: target,
        actual: CGRect(origin: target.origin, size: CGSize(width: 1200, height: 1038)), minimum: CGSize(width: 1000, height: 80)))
    #expect(horizontal.size == CGSize(width: 1036, height: target.height))
}

@Test func growthRealClampsAndInsufficientMinimumRoomDoNotTriggerShrinkRecovery() {
    let before = CGRect(x: 0, y: 0, width: 1200, height: 1050)
    let target = CGRect(x: 10, y: 10, width: 1100, height: 1038)
    let minimum = CGSize(width: 100, height: 80)
    // A real constrained resize already left the old axis; it belongs to
    // minimum fitting, rather than the unchanged-axis recovery path.
    #expect(TilingShrinkRecovery.intermediateFrame(before: before, requested: target,
        actual: CGRect(origin: target.origin, size: CGSize(width: 1150, height: 1044)), minimum: minimum) == nil)
    #expect(TilingShrinkRecovery.intermediateFrame(before: before, requested: before.insetBy(dx: -20, dy: -20),
        actual: before, minimum: minimum) == nil)
    #expect(TilingShrinkRecovery.intermediateFrame(before: before, requested: target,
        actual: before, minimum: CGSize(width: 1096, height: 1034)) == nil)
    #expect(TilingShrinkRecovery.intermediateFrame(before: before, requested: target,
        actual: before, minimum: CGSize(width: 1101, height: 80)) == nil)
    #expect(TilingShrinkRecovery.intermediateFrame(before: before, requested: target,
        actual: before, minimum: CGSize(width: CGFloat.nan, height: 80)) == nil)
}

@Test func cancellationCanRestoreTheLastRecoveryCommandButLeavesAManualMoveUntouched() throws {
    let before = CGRect(x: 953, y: -1050, width: 963, height: 1050)
    let target = CGRect(x: 959, y: -1044, width: 951, height: 1038)
    let stuck = CGRect(x: 959, y: -1044, width: 951, height: 1050)
    let intermediate = try #require(TilingShrinkRecovery.intermediateFrame(before: before, requested: target,
        actual: stuck, minimum: CGSize(width: 701, height: 80)))
    #expect(TilingMutationPolicy.frameIsUnchanged(intermediate, lastCommanded: intermediate))
    #expect(!TilingMutationPolicy.frameIsUnchanged(intermediate, lastCommanded: target))
    #expect(!TilingMutationPolicy.frameIsUnchanged(intermediate.offsetBy(dx: 30, dy: 0), lastCommanded: intermediate))
    #expect(TilingMutationPolicy.frameIsUnchanged(target, lastCommanded: target))
    #expect(!TilingMutationPolicy.frameIsUnchanged(target.offsetBy(dx: 0, dy: -30), lastCommanded: target))
}

@Test func aVerifiedSmallerFramePreventsALaterGrowthMismatchFromInventingALargerMinimum() throws {
    let before = CGRect(x: 953, y: -1050, width: 963, height: 1050)
    let target = CGRect(x: 959, y: -1044, width: 951, height: 1038)
    let stuck = CGRect(x: 959, y: -1044, width: 951, height: 1050)
    let minimum = CGSize(width: 701, height: 80)
    let verified = try #require(TilingShrinkRecovery.intermediateFrame(before: before, requested: target, actual: stuck, minimum: minimum))
    let lateFrame = CGRect(origin: target.origin, size: CGSize(width: target.width, height: 1044))
    let failure = TilingPlacementFailure.classify(settlement: .stableMismatch, before: verified, requested: target,
        actual: lateFrame, minimum: minimum, screenSize: CGSize(width: 1920, height: 1200),
        writesAccepted: true, permanentFailure: false, unavailable: false, cancelled: false)
    #expect(failure == .unconfirmed)
    #expect(!failure.refusesWindow)
    // The observed 974pt intermediate is already proof that 1044pt is not
    // this window's minimum, even on a display tall enough to pass the cap.
    #expect(verified.height == 974 && lateFrame.height > target.height)
}

@Test func aRealWidthClampTakesPriorityOverAnUnchangedStickyHeight() {
    let before = CGRect(x: 0, y: 0, width: 1200, height: 1050)
    let target = CGRect(x: 10, y: 10, width: 600, height: 1038)
    let mixed = CGRect(origin: target.origin, size: CGSize(width: 701, height: 1050))
    let failure = TilingPlacementFailure.classify(settlement: .stableMismatch, before: before, requested: target,
        actual: mixed, minimum: CGSize(width: 100, height: 80), screenSize: CGSize(width: 1920, height: 1050),
        writesAccepted: true, permanentFailure: false, unavailable: false, cancelled: false)
    // Recovery is reserved for .unconfirmed; this limit must first reach the
    // existing geometry fitter, with the unchanged height still unlearned.
    #expect(failure == .minimum(CGSize(width: 701, height: 80)))
    #expect(failure.refusesWindow)
}
