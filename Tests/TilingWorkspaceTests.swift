import Testing
import Foundation
#if SWIFT_PACKAGE
@testable import DeskWispCore
#endif

private let firstDesktopID = "E73E0637-205C-4DC5-9D42-75AA940D8481"
private let secondDesktopID = "394CB1D4-244A-472E-B156-28AADE933BFC"
private func testDisplay(_ id: String, x: CGFloat = 0) -> DisplayChoice {
    .init(id: id, number: 1, name: "Display", frame: CGRect(x: x, y: 0, width: 1600, height: 1000), visibleFrame: CGRect(x: x, y: 0, width: 1600, height: 970))
}
private func managedDisplay(_ id: String, current: UInt64 = 12) -> [String: Any] {
    ["Display Identifier": id, "Current Space": ["id64": NSNumber(value: current)], "Spaces": [
        ["id64": NSNumber(value: 11), "uuid": firstDesktopID, "type": NSNumber(value: 0)],
        ["id64": NSNumber(value: 90), "uuid": UUID().uuidString, "type": NSNumber(value: 4)],
        ["id64": NSNumber(value: 12), "uuid": secondDesktopID, "type": NSNumber(value: 0)]
    ]]
}

@Test func desktopCatalogUsesUUIDsAndNormalDesktopOrdinals() throws {
    let catalog = try #require(TilingDesktopCatalog.parse(managedDisplays: [managedDisplay("display")], displays: [testDisplay("display")]))
    #expect(catalog.desktops.map(\.id) == [firstDesktopID, secondDesktopID])
    #expect(catalog.desktops.map(\.ordinal) == [1, 2])
    #expect(catalog.currentDesktop(for: "display")?.id == secondDesktopID)
    #expect(catalog.currentDesktop(for: "display")?.settingsKey == "display/12/landscape")
    #expect(catalog.locations(for: [11, 90], frame: CGRect(x: 8, y: 8, width: 500, height: 500)) == [.init(displayID: "display", desktopID: firstDesktopID)])
}

@Test func unknownDesktopIdentityCannotBecomeAnApparentlyCompleteCatalog() {
    var entry = managedDisplay("display")
    var spaces = entry["Spaces"] as! [[String: Any]]
    spaces[0].removeValue(forKey: "uuid"); entry["Spaces"] = spaces
    #expect(TilingDesktopCatalog.parse(managedDisplays: [entry], displays: [testDisplay("display")]) == nil)
    #expect(TilingDesktopCatalog.parse(managedDisplays: [managedDisplay("a"), managedDisplay("b")], displays: [testDisplay("missing")]) == nil)
}

@Test func nativeDefaultDesktopKeepsItsIdentityAcrossReorderingAndRuntimeRenumbering() throws {
    var entry = managedDisplay("display")
    var spaces = entry["Spaces"] as! [[String: Any]]
    spaces[0]["uuid"] = ""; entry["Spaces"] = spaces
    let before = try #require(TilingDesktopCatalog.parse(managedDisplays: [entry], displays: [testDisplay("display")]))
    #expect(before.desktops[0].id == TilingDesktopIdentity.nativeDefault)
    spaces[0]["id64"] = NSNumber(value: 1011)
    entry["Spaces"] = Array(spaces.reversed())
    let after = try #require(TilingDesktopCatalog.parse(managedDisplays: [entry], displays: [testDisplay("display")]))
    let native = try #require(after.desktops.first { $0.id == TilingDesktopIdentity.nativeDefault })
    #expect(native.ordinal == 2)
    #expect(native.runtimeID == 1011)
    #expect(native.location == before.desktops[0].location)
    spaces[2]["uuid"] = ""; entry["Spaces"] = spaces
    #expect(TilingDesktopCatalog.parse(managedDisplays: [entry], displays: [testDisplay("display")]) == nil)
    spaces[0]["uuid"] = NSNumber(value: 0); entry["Spaces"] = spaces
    #expect(TilingDesktopCatalog.parse(managedDisplays: [entry], displays: [testDisplay("display")]) == nil)
}

@Test func workspaceReadFailureOrWindowLifecycleChangeCannotSaveAnEmptyCompleteDesk() {
    let document = WindowReference(id: 10, pid: 1), newDocument = WindowReference(id: 11, pid: 1), decoration = WindowReference(id: 20, pid: 2)
    #expect(TilingWorkspaceReadPolicy.isComplete(before: [document], after: [document], applicationPIDs: [1], unreadable: false))
    #expect(!TilingWorkspaceReadPolicy.isComplete(before: [document], after: [document], applicationPIDs: [1], unreadable: true))
    #expect(!TilingWorkspaceReadPolicy.isComplete(before: [document], after: [document, newDocument], applicationPIDs: [1], unreadable: false))
    #expect(!TilingWorkspaceReadPolicy.isComplete(before: [document], after: [], applicationPIDs: [1], unreadable: false))
    #expect(TilingWorkspaceReadPolicy.isComplete(before: [document], after: [document, decoration], applicationPIDs: [1], unreadable: false))
}

@Test func offscreenAndUtilityAXRowsDoNotMakeTheVisibleDesktopUnreadable() {
    let visible = WindowReference(id: 10, pid: 1), offscreen = WindowReference(id: 11, pid: 1)
    #expect(TilingWorkspaceReadPolicy.windowDecision(reference: offscreen, applicationPID: 1, visible: [visible], standard: nil) == .skip)
    #expect(TilingWorkspaceReadPolicy.windowDecision(reference: offscreen, applicationPID: 1, visible: [visible], standard: true) == .skip)
    #expect(TilingWorkspaceReadPolicy.windowDecision(reference: nil, applicationPID: 1, visible: [visible], standard: false) == .skip)
    #expect(TilingWorkspaceReadPolicy.windowDecision(reference: nil, applicationPID: 1, visible: [visible], standard: nil) == .skip)
    #expect(TilingWorkspaceReadPolicy.windowDecision(reference: nil, applicationPID: 1, visible: [visible], standard: true) == .unreadable)
    #expect(TilingWorkspaceReadPolicy.windowDecision(reference: visible, applicationPID: 1, visible: [visible], standard: nil) == .unreadable)
    #expect(TilingWorkspaceReadPolicy.windowDecision(reference: visible, applicationPID: 2, visible: [visible], standard: true) == .unreadable)
    #expect(TilingWorkspaceReadPolicy.windowDecision(reference: visible, applicationPID: 1, visible: [visible], standard: true) == .inspect)
}

@Test func sharedDesktopsRemainSeparatedByPhysicalMonitor() throws {
    let catalog = try #require(TilingDesktopCatalog.parse(managedDisplays: [managedDisplay("Main")], displays: [testDisplay("left", x: -1600), testDisplay("right")]))
    #expect(catalog.desktops.count == 4)
    #expect(catalog.locations(for: [11], frame: CGRect(x: -1592, y: 8, width: 500, height: 500)) == [.init(displayID: "left", desktopID: firstDesktopID)])
    #expect(catalog.locations(for: [12], frame: CGRect(x: 8, y: 8, width: 500, height: 500)) == [.init(displayID: "right", desktopID: secondDesktopID)])
}

@Test func setupCoverageSeparatesUncapturedAndUnavailableDesktops() throws {
    let catalog = try #require(TilingDesktopCatalog.parse(managedDisplays: [managedDisplay("display")], displays: [testDisplay("display")]))
    let captured = TilingSetupDesktop(id: firstDesktopID, ordinal: 1, settings: .init(), tiles: [], normalizedFrames: [], verifiedVisibleCapture: true)
    let unavailable = TilingSetupDesktop(id: UUID().uuidString, ordinal: 3, settings: .init(), tiles: [], normalizedFrames: [], verifiedVisibleCapture: true)
    let setup = TilingSetup(name: "Desk", displays: [.init(id: "display", name: "Display", settings: .init(), tiles: [], desktops: [captured, unavailable])])
    let coverage = catalog.coverage(of: setup)
    #expect(coverage.captured == [.init(displayID: "display", desktopID: firstDesktopID)])
    #expect(coverage.uncaptured == [.init(displayID: "display", desktopID: secondDesktopID)])
    #expect(coverage.unavailable.count == 1)
    #expect(!coverage.isComplete)
    let legacy = TilingSetup(name: "Old", displays: [.init(id: "display", name: "Display", settings: .init(), tiles: [["/Applications/Browser.app"]])])
    #expect(catalog.coverage(of: legacy).captured.isEmpty)
}

@Test func threeVisibleDesktopCapturesCannotClaimSixDesktopCoverage() throws {
    let displays = [testDisplay("one"), testDisplay("two", x: 1600), testDisplay("three", x: 3200)]
    let catalog = try #require(TilingDesktopCatalog.parse(managedDisplays: displays.map { managedDisplay($0.id) }, displays: displays))
    let captured = catalog.displays.map { display -> TilingSetupDisplay in
        let sections = catalog.desktops.filter { $0.displayID == display.id }.map { desktop in
            TilingSetupDesktop(id: desktop.id, ordinal: desktop.ordinal, settings: .init(),
                               tiles: [[desktop.isCurrent ? "/Applications/Browser.app" : "/Applications/Unverified.app"]],
                               verifiedVisibleCapture: desktop.isCurrent)
        }
        return .init(id: display.id, name: display.name, settings: .init(), tiles: [], desktops: sections)
    }
    let setup = TilingSetup(name: "Three visited desktops", displays: captured)
    let coverage = catalog.coverage(of: setup)
    #expect(catalog.desktops.count == 6)
    #expect(setup.desktopCount == 3)
    #expect(setup.unverifiedDesktopCount == 3)
    #expect(setup.windowCount == 3)
    #expect(setup.allAppPaths == ["/Applications/Browser.app"])
    #expect(coverage.captured.count == 3)
    #expect(coverage.uncaptured.count == 3)
    #expect(!coverage.isComplete)
}

@Test func guidedCaptureTopologyAllowsSpaceSwitchesButNotDisplayOrDesktopChanges() throws {
    let displays = [testDisplay("display")]
    let before = try #require(TilingDesktopCatalog.parse(managedDisplays: [managedDisplay("display", current: 11)], displays: displays))
    let switched = try #require(TilingDesktopCatalog.parse(managedDisplays: [managedDisplay("display", current: 12)], displays: displays))
    #expect(before != switched)
    #expect(before.hasSameTopology(as: switched))
    var entry = managedDisplay("display")
    var spaces = entry["Spaces"] as! [[String: Any]]
    spaces.append(["id64": NSNumber(value: 13), "uuid": UUID().uuidString, "type": NSNumber(value: 0)])
    entry["Spaces"] = spaces
    let extra = try #require(TilingDesktopCatalog.parse(managedDisplays: [entry], displays: displays))
    #expect(!before.hasSameTopology(as: extra))
    let moved = try #require(TilingDesktopCatalog.parse(managedDisplays: [managedDisplay("display")], displays: [testDisplay("display", x: -1600)]))
    #expect(!before.hasSameTopology(as: moved))
}

@Test func workspaceGroupingPreservesSideTileOrderAndStacks() throws {
    let area = CGRect(x: 0, y: 0, width: 1600, height: 1000)
    var settings = TilingScreenSettings(); settings.layout = .side; settings.capacity = 3
    let frames = TilingGeometry.frames(in: area, settings: settings, count: 3)
    let browser = WindowReference(id: 40, pid: 10), notes = WindowReference(id: 50, pid: 20), calendar = WindowReference(id: 60, pid: 30), extra = WindowReference(id: 70, pid: 40)
    let candidates: [TilingWorkspaceGrouping.Candidate] = [
        .init(reference: calendar, path: "/Applications/Calendar.app", frame: frames[2]),
        .init(reference: extra, path: "/Applications/Editor.app", frame: frames[1]),
        .init(reference: browser, path: "/Applications/Browser.app", frame: frames[0]),
        .init(reference: notes, path: "/Applications/Notes.app", frame: frames[1])
    ]
    let tiles = try #require(TilingWorkspaceGrouping.group(candidates, in: area, settings: settings))
    #expect(tiles.map(\.references) == [[browser], [notes, extra], [calendar]])
    #expect(tiles.map(\.frame) == frames)
    #expect(tiles.map(\.paths) == [["/Applications/Browser.app"], ["/Applications/Notes.app", "/Applications/Editor.app"], ["/Applications/Calendar.app"]])
}

@Test func workspaceGroupingKeepsClockwiseGridOrder() throws {
    let area = CGRect(x: 0, y: 0, width: 1600, height: 1000)
    var settings = TilingScreenSettings(); settings.capacity = 4
    let frames = TilingGeometry.frames(in: area, settings: settings, count: 4)
    let candidates = frames.enumerated().reversed().map { index, frame in
        TilingWorkspaceGrouping.Candidate(reference: .init(id: UInt32(index + 1), pid: 1), path: "/Applications/Editor.app", frame: frame)
    }
    let tiles = try #require(TilingWorkspaceGrouping.group(candidates, in: area, settings: settings))
    #expect(tiles.map(\.references).flatMap { $0.map(\.id) } == [1, 2, 3, 4])
}

@Test func workspaceGroupingAllowsOnlySystemTerminalCellUnderfill() throws {
    let area = CGRect(x: 0, y: 0, width: 1600, height: 1000)
    var settings = TilingScreenSettings(); settings.layout = .side; settings.capacity = 3
    let frames = TilingGeometry.frames(in: area, settings: settings, count: 3)
    let browser = TilingWorkspaceGrouping.Candidate(reference: .init(id: 1, pid: 1), path: "/Applications/Browser.app", frame: frames[0])
    let notes = TilingWorkspaceGrouping.Candidate(reference: .init(id: 2, pid: 2), path: "/Applications/Notes.app", frame: frames[1])
    var rounded = frames[2]; rounded.size.height -= 12
    let terminal = TilingWorkspaceGrouping.Candidate(reference: .init(id: 3, pid: 3), path: "/System/Applications/Utilities/Terminal.app", frame: rounded)
    let terminalStack = TilingWorkspaceGrouping.Candidate(reference: .init(id: 4, pid: 4), path: "/Applications/Editor.app", frame: frames[2])
    let tiles = try #require(TilingWorkspaceGrouping.group([terminal, terminalStack, notes, browser], in: area, settings: settings))
    #expect(tiles.count == 3)
    #expect(Set(tiles[2].references.map(\.id)) == [3, 4])
    #expect(tiles[2].frame == frames[2])
    let ordinary = TilingWorkspaceGrouping.Candidate(reference: terminal.reference, path: "/Applications/OtherTerminal.app", frame: rounded)
    #expect(TilingWorkspaceGrouping.group([ordinary, terminalStack, notes, browser], in: area, settings: settings)?.count == 4)
}

@Test func unmatchedWorkspaceGeometryIsDeterministicAndBounded() throws {
    let area = CGRect(x: 0, y: 0, width: 1600, height: 1000)
    let candidates: [TilingWorkspaceGrouping.Candidate] = [
        .init(reference: .init(id: 3, pid: 1), path: "/Applications/Editor.app", frame: CGRect(x: 600, y: 8, width: 350, height: 300)),
        .init(reference: .init(id: 2, pid: 1), path: "/Applications/Editor.app", frame: CGRect(x: 600, y: 600, width: 350, height: 300)),
        .init(reference: .init(id: 1, pid: 1), path: "/Applications/Editor.app", frame: CGRect(x: 8, y: 600, width: 350, height: 300))
    ]
    let forward = try #require(TilingWorkspaceGrouping.group(candidates, in: area, settings: .init()))
    let reverse = try #require(TilingWorkspaceGrouping.group(candidates.reversed(), in: area, settings: .init()))
    #expect(forward.map(\.references) == reverse.map(\.references))
    #expect(forward.flatMap(\.references).map(\.id) == [1, 2, 3])
    #expect(TilingWorkspaceGrouping.group([candidates[0], candidates[0]], in: area, settings: .init()) == nil)
    let excessive = (0..<65).map { index in
        TilingWorkspaceGrouping.Candidate(reference: .init(id: UInt32(index + 1), pid: 1), path: "/Applications/Editor.app", frame: CGRect(x: index * 10, y: 0, width: 5, height: 5))
    }
    #expect(TilingWorkspaceGrouping.group(excessive, in: area, settings: .init()) == nil)
}
