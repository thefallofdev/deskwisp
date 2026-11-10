import Testing
import Foundation
#if SWIFT_PACKAGE
@testable import DeskWispCore
#endif

private func guideCatalog(current: Int = 1, width: CGFloat = 1600) -> TilingDesktopCatalog {
    let displays = (1...3).map { index in
        DisplayChoice(id: "screen-\(index)", number: index, name: "Display \(index)",
                      frame: CGRect(x: CGFloat(index - 1) * width, y: 0, width: width, height: 1000),
                      visibleFrame: CGRect(x: CGFloat(index - 1) * width, y: 0, width: width, height: 970))
    }
    let desktops = displays.flatMap { display in
        (1...2).map { ordinal in
            TilingDesktopDescriptor(id: "desktop-\(display.id)-\(ordinal)", runtimeID: UInt64(display.number * 10 + ordinal),
                                    displayID: display.id, ordinal: ordinal, isCurrent: ordinal == current, orientation: "landscape")
        }
    }
    return .init(displays: displays, desktops: desktops)
}

private func guideCandidate(_ number: UInt32, launch: TimeInterval = 1000) -> TilingAdmission.Candidate {
    .init(reference: .init(id: number, pid: 100), path: "/Applications/Browser.app", launchDate: Date(timeIntervalSinceReferenceDate: launch))
}

private func guideStage(_ catalog: TilingDesktopCatalog, windows: [TilingAdmission.Candidate]) -> ([TilingSetupDisplay], [TilingDesktopLocation: [WindowReference]]) {
    var references: [TilingDesktopLocation: [WindowReference]] = [:]
    let displays = catalog.displays.map { display in
        let desktop = catalog.currentDesktop(for: display.id)!
        let window = windows[display.number - 1]
        references[desktop.location] = [window.reference]
        return TilingSetupDisplay(id: display.id, name: display.name, settings: .init(), tiles: [], desktops: [
            .init(id: desktop.id, ordinal: desktop.ordinal, settings: .init(), tiles: [[window.path]], verifiedVisibleCapture: true)
        ])
    }
    return (displays, references)
}

@Test func guidedCaptureNeedsEveryDesktopBeforeTheDraftIsComplete() throws {
    let first = guideCatalog(), second = guideCatalog(current: 2)
    let windows = (1...6).map { guideCandidate(UInt32($0)) }
    let original = TilingSetup(name: "Daily", displays: [])
    var guide = TilingSetupCaptureSession(setup: original, catalog: first, baseline: windows)
    #expect(guide.covered == 0 && guide.total == 6 && !guide.isComplete)
    let firstStage = guideStage(first, windows: Array(windows.prefix(3)))
    try guide.stage(displays: firstStage.0, references: firstStage.1, catalog: first)
    #expect(guide.covered == 3 && !guide.isComplete)
    #expect(guide.draft.desktopCount == 3 && guide.draft.windowCount == 3)
    let secondStage = guideStage(second, windows: Array(windows.suffix(3)))
    try guide.stage(displays: secondStage.0, references: secondStage.1, catalog: second)
    #expect(guide.covered == 6 && guide.isComplete)
    #expect(guide.draft.desktopCount == 6 && guide.draft.windowCount == 6)
    #expect(guide.references.count == 6)
    #expect(Set(guide.selectedCandidates.map(\.reference)) == Set(windows.map(\.reference)))
    // Draft staging has no effect on the original saved value.
    #expect(original.displays.isEmpty)
}

@Test func guidedCaptureRejectsNewSameAppWindowsAndChangedProcessIdentities() throws {
    let catalog = guideCatalog()
    let original = guideCandidate(1)
    var guide = TilingSetupCaptureSession(setup: .init(name: "Daily", displays: []), catalog: catalog, baseline: [original])
    #expect(guide.permitsCandidate(original))
    #expect(!guide.permitsCandidate(guideCandidate(2)))
    #expect(!guide.permitsCandidate(guideCandidate(1, launch: 2000)))
    #expect(!guide.permitsCandidate(.init(reference: original.reference, path: "/Applications/Other.app", launchDate: original.launchDate)))
    let unknown = guideStage(catalog, windows: [guideCandidate(2), guideCandidate(3), guideCandidate(4)])
    #expect(throws: TilingSetupCaptureSession.Failure.unknownWindow) {
        try guide.stage(displays: unknown.0, references: unknown.1, catalog: catalog)
    }
    #expect(guide.covered == 0 && guide.draft.displays.isEmpty)
}

@Test func changingDesktopsIsExpectedButChangingTopologyInvalidatesCapture() throws {
    let catalog = guideCatalog()
    let windows = (1...3).map { guideCandidate(UInt32($0)) }
    var guide = TilingSetupCaptureSession(setup: .init(name: "Daily", displays: []), catalog: catalog, baseline: windows)
    #expect(guide.matchesTopology(guideCatalog(current: 2)))
    #expect(!guide.matchesTopology(guideCatalog(width: 1920)))
    let added = TilingDesktopDescriptor(id: "new-desktop", runtimeID: 99, displayID: "screen-1",
                                       ordinal: 3, isCurrent: false, orientation: "landscape")
    #expect(!guide.matchesTopology(.init(displays: catalog.displays, desktops: catalog.desktops + [added])))
    let stage = guideStage(catalog, windows: windows)
    #expect(throws: TilingSetupCaptureSession.Failure.topologyChanged) {
        try guide.stage(displays: stage.0, references: stage.1, catalog: guideCatalog(width: 1920))
    }
    #expect(guide.covered == 0 && guide.draft.displays.isEmpty)
}

@Test func unavailableOrUnverifiedSectionsCannotCountAsCaptured() throws {
    let catalog = guideCatalog()
    let windows = (1...3).map { guideCandidate(UInt32($0)) }
    var guide = TilingSetupCaptureSession(setup: .init(name: "Daily", displays: []), catalog: catalog, baseline: windows)
    var stage = guideStage(catalog, windows: windows)
    stage.0[0].desktops![0].verifiedVisibleCapture = false
    #expect(throws: TilingSetupCaptureSession.Failure.unverifiedDesktop) {
        try guide.stage(displays: stage.0, references: stage.1, catalog: catalog)
    }
    stage = guideStage(guideCatalog(current: 2), windows: windows)
    #expect(throws: TilingSetupCaptureSession.Failure.unverifiedDesktop) {
        try guide.stage(displays: stage.0, references: stage.1, catalog: catalog)
    }
    #expect(guide.covered == 0)
}

@Test func verifiedEmptyDesktopsRequireExplicitEmptySectionsAndRecaptureDoesNotDoubleCount() throws {
    let catalog = guideCatalog()
    var guide = TilingSetupCaptureSession(setup: .init(name: "Daily", displays: []), catalog: catalog, baseline: [])
    let desktop = catalog.currentDesktop(for: "screen-1")!
    let display = TilingSetupDisplay(id: "screen-1", name: "Display 1", settings: .init(), tiles: [], desktops: [
        .init(id: desktop.id, ordinal: desktop.ordinal, settings: .init(), tiles: [], normalizedFrames: [], verifiedVisibleCapture: true)
    ])
    #expect(throws: TilingSetupCaptureSession.Failure.inconsistentWindows) {
        try guide.stage(displays: [display], references: [:], catalog: catalog)
    }
    try guide.stage(displays: [display], references: [desktop.location: []], catalog: catalog)
    try guide.stage(displays: [display], references: [desktop.location: []], catalog: catalog)
    #expect(guide.covered == 1 && !guide.isComplete)
    #expect(guide.draft.windowCount == 0)
}

@Test func discardingAnIncompleteGuideLeavesThePreviousSetupUntouched() throws {
    let catalog = guideCatalog()
    let windows = (1...3).map { guideCandidate(UInt32($0)) }
    let desktop = catalog.currentDesktop(for: "screen-1")!
    let previous = TilingSetup(name: "Daily", displays: [
        .init(id: "screen-1", name: "Display 1", settings: .init(), tiles: [], desktops: [
            .init(id: desktop.id, ordinal: 1, settings: .init(), tiles: [["/Applications/Old.app"]], verifiedVisibleCapture: true)
        ])
    ])
    var guide: TilingSetupCaptureSession? = .init(setup: previous, catalog: catalog, baseline: windows)
    let stage = guideStage(catalog, windows: windows)
    try guide!.stage(displays: stage.0, references: stage.1, catalog: catalog)
    #expect(guide!.draft != previous && !guide!.isComplete)
    #expect(guide!.selectedCandidates.count == 3)
    guide = nil // Controller cancellation discards the draft value.
    #expect(previous.displays[0].desktops![0].tiles == [["/Applications/Old.app"]])
    #expect(previous.desktopCount == 1 && previous.windowCount == 1)
}
