import Testing
import Cocoa
#if SWIFT_PACKAGE
@testable import DeskWispCore
#endif

@Test func rapidSpacingRequestsKeepOnlyTheLatestSelectedDisplayPass() {
    var requests = TilingReflowRequests()
    var settings = TilingScreenSettings(layout: .side, capacity: 3, gap: 0, mainShare: 0.5)
    for gap in 0...32 {
        settings.gap = Double(gap)
        requests.enqueue(displayID: "screen-A")
    }
    #expect(settings.gap == 32 && settings.mainShare == 0.5 && settings.capacity == 3)
    let pending = requests.take()
    #expect(pending == .display("screen-A"))
    #expect(requests.take() == nil)
    // A real Space/display-context request keeps its wider scope when a later
    // slider sample arrives. Pause/Undo can still discard all queued work.
    requests.enqueue(displayID: nil)
    requests.enqueue(displayID: "screen-A")
    #expect(requests.take() == .all)
    requests.enqueue(displayID: "screen-A")
    requests.cancel()
    #expect(requests.take() == nil)
}

@Test func editsOnTwoDisplaysNeverEnqueueAnUnrelatedDisplay() {
    var requests = TilingReflowRequests()
    requests.enqueue(displayID: "screen-B")
    requests.enqueue(displayID: "screen-C")
    requests.enqueue(displayID: "screen-B")
    #expect(requests.take() == .display("screen-B"))
    // More live samples for C while B is applying stay in C's single pass.
    requests.enqueue(displayID: "screen-C")
    #expect(requests.take() == .display("screen-C"))
    #expect(requests.take() == nil)
    // Only a real global request replaces explicit targets with every desk.
    requests.enqueue(displayID: "screen-B")
    requests.enqueue(displayID: "screen-C")
    requests.enqueue(displayID: nil)
    #expect(requests.take() == .all)
    #expect(requests.take() == nil)
}

@Test func ownSettingsDragCannotCaptureTheWindowMovingBehindIt() {
    var capture = TilingPointerCapture()
    let external = capture.begin(ownInterface: false)!
    #expect(capture.accepts(external, buttonDown: true))
    // Clicking a slider belongs to DeskWisp even when its screen coordinates
    // overlap a managed document, which may move during the live preview.
    #expect(capture.begin(ownInterface: true) == nil)
    #expect(!capture.accepts(external, buttonDown: true))
    #expect(capture.begin(ownInterface: false, busy: true) == nil)
    // A busy pass may roll back after a click. Native input proceeds, while
    // those programmatic frame changes cannot become a captured window drag.
    #expect(!capture.accepts(external, buttonDown: true))
}

@Test func pointerRepliesAfterReleaseSettingsChangeOrAnotherGestureAreDiscarded() {
    var capture = TilingPointerCapture()
    let first = capture.begin(ownInterface: false)!
    capture.invalidate() // Mouse up before an asynchronous hit-test returns.
    #expect(!capture.accepts(first, buttonDown: false))
    let next = capture.begin(ownInterface: false)!
    #expect(!capture.accepts(first, buttonDown: true))
    #expect(capture.accepts(next, buttonDown: true))
    capture.invalidate() // A layout setting changed while validation awaited AX.
    #expect(!capture.isCurrent(next))
}

@Test func positionOnlyChangesCannotBecomeFullHeightAppMinimums() {
    let screen = CGSize(width: 1920, height: 1055)
    let chromeBefore = CGRect(x: 1920, y: 25, width: 1440, height: 1050)
    let requested = CGRect(x: 1931, y: 36, width: 943, height: 511)
    let chromeActual = CGRect(x: 1931, y: 36, width: 943, height: 1050)
    #expect(TilingMinimumLearning.constrainedSize(before: chromeBefore, requested: requested, actual: chromeActual,
        minimum: CGSize(width: 100, height: 80), screenSize: screen) == CGSize(width: 100, height: 80))
    let notesBefore = CGRect(x: 1920, y: 25, width: 900, height: 1028)
    let notesActual = CGRect(x: 1931, y: 36, width: 943, height: 1028)
    #expect(TilingMinimumLearning.constrainedSize(before: notesBefore, requested: requested, actual: notesActual,
        minimum: CGSize(width: 701, height: 80), screenSize: screen) == CGSize(width: 701, height: 80))
}

@Test func learningRequiresARealPerAxisShrinkAndTheDestinationDisplayLimit() {
    let before = CGRect(x: 0, y: 0, width: 1200, height: 900)
    let requested = CGRect(x: 20, y: 20, width: 600, height: 400)
    let clamped = CGRect(x: 20, y: 20, width: 701, height: 575)
    #expect(TilingMinimumLearning.constrainedSize(before: before, requested: requested, actual: clamped,
        minimum: CGSize(width: 100, height: 80), screenSize: CGSize(width: 1920, height: 1055)) == CGSize(width: 701, height: 575))
    #expect(TilingMinimumLearning.constrainedSize(before: before, requested: requested, actual: clamped,
        minimum: CGSize(width: 750, height: 600), screenSize: CGSize(width: 1920, height: 1055)) == CGSize(width: 750, height: 600))
    // A taller connected monitor must not make a nearly full-height frame on
    // this smaller destination look like a plausible application minimum.
    let tallBefore = CGRect(x: 0, y: 0, width: 1200, height: 1400)
    let nearFull = CGRect(x: 20, y: 20, width: 600, height: 1028)
    #expect(TilingMinimumLearning.constrainedSize(before: tallBefore, requested: requested, actual: nearFull,
        minimum: CGSize(width: 100, height: 80), screenSize: CGSize(width: 1920, height: 1055)) == CGSize(width: 100, height: 80))
}

@Test func legacyUntrustedMinimumsAreRetainedButNeverLoadedIntoTheNewCache() {
    let name = "DeskWispSpacingTests.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: name)!
    defer { defaults.removePersistentDomain(forName: name) }
    let old = ["/Applications/Browser.app": [100.0, 1050.0], "/System/Applications/Notes.app": [701.0, 1028.0]]
    defaults.set(old, forKey: "TilingMinimums.v1")
    #expect(TilingMinimumCache.load(from: defaults).isEmpty)
    let native = ["/System/Applications/Notes.app": CGSize(width: 701, height: 80)]
    TilingMinimumCache.save(native, to: defaults)
    #expect(TilingMinimumCache.load(from: defaults) == native)
    #expect(defaults.dictionary(forKey: "TilingMinimums.v1") as? [String: [Double]] == old)
}

@Test func aNewFeasibleMinimumRefitsThreeSlotsThroughTheWholeSpacingRange() throws {
    let screen = CGRect(x: 1920, y: 0, width: 1920, height: 1055)
    let refs = (1...3).map { WindowReference(id: UInt32($0), pid: 100) }
    var assignment = TilingAssignment(stacks: refs.map { [$0] })
    var settings = TilingScreenSettings(layout: .side, capacity: 3, gap: 0, mainShare: 0.5)
    // Calendar's new height limit can fit beside the smaller lower window;
    // moving the shared horizontal split retains every assigned identity.
    let minimums = [CGSize(width: 701, height: 400), CGSize(width: 500, height: 575), CGSize(width: 500, height: 350)]
    for gap in 0...32 {
        settings.gap = Double(gap)
        assignment.reconcile(refs, capacity: 3, active: refs[0], stackOverflow: true)
        let fitted = try #require(TilingGeometry.fittedFrames(in: screen, settings: settings, minimums: minimums))
        #expect(assignment.visible == refs)
        #expect(assignment.stacks == refs.map { [$0] })
        #expect(settings.mainShare == 0.5)
        #expect(fitted.count == 3)
        for (frame, minimum) in zip(fitted, minimums) {
            #expect(frame.width + 0.01 >= minimum.width && frame.height + 0.01 >= minimum.height)
        }
        #expect(abs(fitted[1].minY - fitted[2].maxY - CGFloat(gap)) < 0.01)
    }
    let impossible = [CGSize(width: 701, height: 400), CGSize(width: 500, height: 800), CGSize(width: 500, height: 500)]
    #expect(TilingGeometry.fittedFrames(in: screen, settings: settings, minimums: impossible) == nil)
}
