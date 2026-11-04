import Testing
import Foundation
#if SWIFT_PACKAGE
@testable import DeskWispCore
#endif

private let systemTerminal = "/System/Applications/Utilities/Terminal.app"

@Test func terminalWholeRowsMayUnderfillOnlyAfterStableVerifiedGeometry() {
    let target = CGRect(x: 1913, y: -525, width: 960, height: 525)
    let rounded = CGRect(x: 1913, y: -525, width: 961, height: 519)
    var terminal = TilingFrameSettlement(target: target, path: systemTerminal, terminalMinimum: CGSize(width: 100, height: 80))
    for elapsed in [0.0, 0.10, 0.20] { #expect(terminal.observe(rounded, elapsed: elapsed) == .pending) }
    #expect(terminal.observe(rounded, elapsed: 0.30) == .matched)
    #expect(terminal.latest == rounded)
    for path in ["/System/Applications/Notes.app", "/Applications/Terminal.app", "/Applications/Other/Terminal.app"] {
        var ordinary = TilingFrameSettlement(target: target, path: path, terminalMinimum: CGSize(width: 100, height: 80))
        for elapsed in [0.0, 0.10, 0.20] { _ = ordinary.observe(rounded, elapsed: elapsed) }
        #expect(ordinary.observe(rounded, elapsed: 0.30) == .stableMismatch)
    }
    // Without a confirmed size write, Terminal has the ordinary tolerance.
    var unconfirmedWrite = TilingFrameSettlement(target: target, path: systemTerminal)
    for elapsed in [0.0, 0.10, 0.20] { _ = unconfirmedWrite.observe(rounded, elapsed: elapsed) }
    #expect(unconfirmedWrite.observe(rounded, elapsed: 0.30) == .stableMismatch)
}

@Test func terminalQuantizationNeverAcceptsAnOverlappingOrDistantFrame() {
    let target = CGRect(x: 100, y: 200, width: 960, height: 525)
    let minimum = CGSize(width: 100, height: 80)
    #expect(TilingTerminalQuantization.fits(CGRect(x: 100, y: 200, width: 960, height: 505), requested: target, minimum: minimum, path: systemTerminal))
    for actual in [CGRect(x: 100, y: 200, width: 960, height: 504),
                   CGRect(x: 100, y: 200, width: 960, height: 530),
                   CGRect(x: 105, y: 200, width: 960, height: 519),
                   CGRect(x: 101, y: 200, width: 964, height: 519)] {
        #expect(!TilingTerminalQuantization.fits(actual, requested: target, minimum: minimum, path: systemTerminal))
    }
    #expect(!TilingTerminalQuantization.fits(CGRect(x: 100, y: 200, width: 960, height: 519), requested: target,
        minimum: CGSize(width: 100, height: 520), path: systemTerminal))
    #expect(!TilingTerminalQuantization.isTerminal("/Applications/Terminal.app"))
    #expect(TilingTerminalQuantization.isTerminal("/System/Applications/Utilities/../Utilities/Terminal.app"))
}

@Test func terminalSmallOversizeGetsOneInteriorRequestMeasuredAgainstTheOriginalTile() throws {
    let target = CGRect(x: 1913, y: -513, width: 960, height: 513)
    let oversized = CGRect(x: 1913, y: -513, width: 961, height: 519)
    let minimum = CGSize(width: 100, height: 80)
    let smaller = try #require(TilingTerminalQuantization.smallerRequest(actual: oversized, requested: target, minimum: minimum, path: systemTerminal))
    #expect(smaller == CGRect(x: 1913, y: -513, width: 960, height: 499))
    #expect(target.contains(smaller))
    let interiorCell = CGRect(x: 1913, y: -513, width: 961, height: 505)
    #expect(TilingTerminalQuantization.fits(interiorCell, requested: target, minimum: minimum, path: systemTerminal))
    #expect(!TilingTerminalQuantization.fits(interiorCell, requested: smaller, minimum: minimum, path: systemTerminal))
    #expect(!TilingTerminalQuantization.fits(oversized, requested: target, minimum: minimum, path: systemTerminal))
}

@Test func terminalDownwardRequestRespectsKnownMinimumsAndGeometryOwnershipBounds() throws {
    let target = CGRect(x: 100, y: 200, width: 960, height: 513)
    let oversized = CGRect(x: 100, y: 200, width: 961, height: 519)
    let smaller = try #require(TilingTerminalQuantization.smallerRequest(actual: oversized, requested: target,
        minimum: CGSize(width: 100, height: 500), path: systemTerminal))
    #expect(smaller.height == 500 && smaller.origin == target.origin)
    #expect(TilingTerminalQuantization.smallerRequest(actual: oversized, requested: target, minimum: CGSize(width: 100, height: 510), path: systemTerminal) == nil)
    #expect(TilingTerminalQuantization.smallerRequest(actual: oversized, requested: target, minimum: CGSize(width: 100, height: 514), path: systemTerminal) == nil)
    #expect(TilingTerminalQuantization.smallerRequest(actual: oversized.offsetBy(dx: 5, dy: 0), requested: target, minimum: CGSize(width: 100, height: 80), path: systemTerminal) == nil)
    #expect(TilingTerminalQuantization.smallerRequest(actual: CGRect(x: 100, y: 200, width: 961, height: 534), requested: target,
        minimum: CGSize(width: 100, height: 80), path: systemTerminal) == nil)
    #expect(!TilingMutationPolicy.frameIsUnchanged(oversized.offsetBy(dx: 30, dy: 0), lastCommanded: oversized))
}

@Test func terminalRoundedRowsAreNotLearnedAsNewMinimumsAndPermanentErrorsRemainExplicit() {
    let before = CGRect(x: 100, y: 200, width: 1100, height: 800)
    let target = CGRect(x: 100, y: 200, width: 960, height: 513)
    let rounded = CGRect(x: 100, y: 200, width: 961, height: 519)
    for permanent in [false, true] {
        let failure = TilingPlacementFailure.classify(settlement: .stableMismatch, before: before, requested: target,
            actual: rounded, minimum: CGSize(width: 100, height: 80), screenSize: CGSize(width: 1920, height: 1050),
            writesAccepted: true, permanentFailure: permanent, unavailable: false, cancelled: false, path: systemTerminal)
        #expect(failure == (permanent ? .unsupported : .unconfirmed))
    }
    let rejectedOptionalRequest = TilingPlacementFailure.classify(settlement: .unconfirmed, before: before, requested: target,
        actual: rounded, minimum: CGSize(width: 100, height: 80), screenSize: CGSize(width: 1920, height: 1050),
        writesAccepted: false, permanentFailure: false, unavailable: false, cancelled: false, path: systemTerminal)
    #expect(rejectedOptionalRequest == .unconfirmed && !rejectedOptionalRequest.refusesWindow)
    let ordinary = TilingPlacementFailure.classify(settlement: .stableMismatch, before: before, requested: target,
        actual: rounded, minimum: CGSize(width: 100, height: 80), screenSize: CGSize(width: 1920, height: 1050),
        writesAccepted: true, permanentFailure: false, unavailable: false, cancelled: false, path: "/System/Applications/Notes.app")
    #expect(ordinary == .minimum(CGSize(width: 100, height: 519)))
}

@Test func placedFramesPreserveVerifiedRoundedAndUnchangedGeometryAcrossCoordinateConversion() {
    let roundedRef = WindowReference(id: 11, pid: 100)
    let unchangedRef = WindowReference(id: 12, pid: 101)
    let rounded = CGRect(x: 1913, y: -525, width: 961, height: 519)
    let unchanged = CGRect(x: -1000, y: -900, width: 500, height: 600)
    var result = TilingAXWorker.PlaceResult()
    result.succeeded = true
    result.placedFrames = [roundedRef: rounded, unchangedRef: unchanged]
    let appKit = result.appKitPlacedFrames(primaryTop: 0)
    #expect(appKit[roundedRef] == CGRect(x: 1913, y: 6, width: 961, height: 519))
    #expect(appKit[unchangedRef] == CGRect(x: -1000, y: 300, width: 500, height: 600))
    let wrapped = WindowArranger.PlacementResult(succeeded: true, message: "placed", placedFrames: appKit)
    #expect(wrapped.placedFrames == appKit)
    #expect(TilingMutationPolicy.frameIsUnchanged(rounded, lastCommanded: rounded))
    #expect(!TilingMutationPolicy.frameIsUnchanged(rounded, lastCommanded: CGRect(x: 1913, y: -525, width: 960, height: 525)))
    result.succeeded = false
    #expect(result.appKitPlacedFrames(primaryTop: 0).isEmpty)
}

@Test func terminalStickyEdgeAndCellRoundingRecoverThroughAVerifiedInteriorThenGrowth() throws {
    let target = CGRect(x: 1917, y: -521, width: 948, height: 513)
    let stuck = CGRect(x: 1917, y: -521, width: 947, height: 519)
    let minimum = CGSize(width: 100, height: 80)
    let plan = try #require(TilingTerminalQuantization.recoveryPlan(actual: stuck, requested: target, minimum: minimum, path: systemTerminal))
    #expect(plan.finalRequest == CGRect(x: 1917, y: -521, width: 948, height: 499))
    let interior = try #require(plan.interior)
    #expect(interior == CGRect(x: 1917, y: -521, width: 948, height: 435))
    // The observed first attempt at 499 stayed at 519. Repeating that small
    // shrink is not a verified interior and cannot authorize a growth write.
    var oldAttempt = TilingFrameSettlement(target: plan.finalRequest, path: systemTerminal)
    for elapsed in [0.0, 0.10, 0.20] { _ = oldAttempt.observe(stuck, elapsed: elapsed) }
    #expect(oldAttempt.observe(stuck, elapsed: 0.30) == .stableMismatch)
    #expect(!plan.acceptsInterior(stuck, path: systemTerminal))
    let inwardActual = CGRect(x: 1917, y: -521, width: 947, height: 435)
    var inward = TilingFrameSettlement(target: interior, path: systemTerminal, terminalInterior: plan)
    #expect(inward.observe(inwardActual, elapsed: 0) == .matched)
    let finalActual = CGRect(x: 1917, y: -521, width: 947, height: 505)
    var final = TilingFrameSettlement(target: target, path: systemTerminal, terminalMinimum: minimum)
    for elapsed in [0.0, 0.10, 0.20] { #expect(final.observe(finalActual, elapsed: elapsed) == .pending) }
    #expect(final.observe(finalActual, elapsed: 0.30) == .matched)
    #expect(plan.initialActual == stuck)
    #expect(TilingMutationPolicy.frameIsUnchanged(inwardActual, lastCommanded: inwardActual))
    #expect(TilingMutationPolicy.frameIsUnchanged(finalActual, lastCommanded: finalActual))
    #expect(!TilingMutationPolicy.frameIsUnchanged(finalActual.offsetBy(dx: 30, dy: 0), lastCommanded: finalActual))
}

@Test func terminalInteriorRoundingRequiresProgressOnOnlyTheRepairedAxes() throws {
    let target = CGRect(x: 100, y: 200, width: 948, height: 513)
    let stuck = CGRect(x: 100, y: 200, width: 947, height: 519)
    let minimum = CGSize(width: 100, height: 80)
    let plan = try #require(TilingTerminalQuantization.recoveryPlan(actual: stuck, requested: target, minimum: minimum, path: systemTerminal))
    let interior = try #require(plan.interior)
    let roundedInterior = CGRect(x: 100, y: 200, width: 947, height: 449)
    var inward = TilingFrameSettlement(target: interior, path: systemTerminal, terminalInterior: plan)
    for elapsed in [0.0, 0.10, 0.20] { #expect(inward.observe(roundedInterior, elapsed: elapsed) == .pending) }
    #expect(inward.observe(roundedInterior, elapsed: 0.30) == .matched)
    #expect(plan.acceptsInterior(roundedInterior, path: systemTerminal))
    #expect(!plan.acceptsInterior(CGRect(x: 100, y: 200, width: 935, height: 449), path: systemTerminal))
    #expect(!plan.acceptsInterior(CGRect(x: 100, y: 200, width: 947, height: 497), path: systemTerminal))
    #expect(!plan.acceptsInterior(roundedInterior.offsetBy(dx: 5, dy: 0), path: systemTerminal))
    #expect(!plan.acceptsInterior(CGRect(x: 104, y: 200, width: 952, height: 449), path: systemTerminal))
    let twoAxes = try #require(TilingTerminalQuantization.recoveryPlan(actual: CGRect(x: 100, y: 200, width: 961, height: 519),
        requested: target, minimum: minimum, path: systemTerminal))
    #expect(twoAxes.acceptsInterior(CGRect(x: 100, y: 200, width: 885, height: 449), path: systemTerminal))
    #expect(!twoAxes.acceptsInterior(CGRect(x: 100, y: 200, width: 942, height: 449), path: systemTerminal))
}

@Test func terminalInteriorNeverBypassesKnownMinimumsOrAFeasibleSingleFloorFallback() throws {
    let target = CGRect(x: 100, y: 200, width: 948, height: 513)
    let stuck = CGRect(x: 100, y: 200, width: 947, height: 519)
    let limited = try #require(TilingTerminalQuantization.recoveryPlan(actual: stuck, requested: target,
        minimum: CGSize(width: 100, height: 450), path: systemTerminal))
    #expect(limited.interior?.height == 450)
    #expect(!limited.acceptsInterior(CGRect(x: 100, y: 200, width: 947, height: 449), path: systemTerminal))
    let closeToFloor = try #require(TilingTerminalQuantization.recoveryPlan(actual: stuck, requested: target,
        minimum: CGSize(width: 100, height: 490), path: systemTerminal))
    #expect(closeToFloor.interior?.height == 490)
    #expect(!closeToFloor.acceptsInterior(CGRect(x: 100, y: 200, width: 947, height: 497), path: systemTerminal))
    let floorOnly = try #require(TilingTerminalQuantization.recoveryPlan(actual: stuck, requested: target,
        minimum: CGSize(width: 100, height: 500), path: systemTerminal))
    #expect(floorOnly.finalRequest.height == 500)
    #expect(floorOnly.interior == nil)
    #expect(TilingTerminalQuantization.recoveryPlan(actual: stuck, requested: target,
        minimum: CGSize(width: 100, height: 510), path: systemTerminal) == nil)
}
