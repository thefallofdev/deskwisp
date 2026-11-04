import Testing
import Foundation
#if SWIFT_PACKAGE
@testable import DeskWispCore
#endif

private let tilingLandscape = CGRect(x: -1920, y: 42, width: 1920, height: 1080)

@Test(arguments: TilingLayout.allCases)
func tilingFramesStayInsideUsableDisplayWithoutOverlap(layout: TilingLayout) {
    let displays = [tilingLandscape, CGRect(x: 1920, y: -400, width: 1080, height: 1920),
                    CGRect(x: 0, y: 0, width: 3440, height: 1440)]
    for display in displays {
        for count in 1...5 {
            var settings = TilingScreenSettings()
            settings.layout = layout; settings.capacity = count; settings.gap = 16; settings.mainShare = 0.6
            settings.reservedEdge = .left; settings.reservedSpace = 90
            let area = TilingGeometry.workArea(in: display, settings: settings)
            let frames = TilingGeometry.frames(in: display, settings: settings, count: count)
            #expect(frames.count == min(count, TilingGeometry.maxCapacity(in: display, layout: layout)))
            #expect(frames.allSatisfy { area.contains($0) && $0.width > 0 && $0.height > 0 })
            for i in frames.indices {
                for j in frames.indices where i != j { #expect(!frames[i].intersects(frames[j])) }
            }
        }
    }
}

@Test func gridUsesPrimaryThenRightStackAndClockwiseFourWindows() {
    var settings = TilingScreenSettings()
    settings.capacity = 4
    let three = TilingGeometry.frames(in: tilingLandscape, settings: settings, count: 3)
    #expect(three[0].height == tilingLandscape.height - 16)
    #expect(three[1].minX == three[2].minX)
    #expect(three[1].minY > three[2].minY)
    #expect(abs(three[1].minX - three[0].maxX - 8) < 0.001)
    let four = TilingGeometry.frames(in: tilingLandscape, settings: settings, count: 4)
    #expect(four[0].midX < four[1].midX)
    #expect(four[1].midY > four[2].midY)
    #expect(four[2].midX > four[3].midX)
    #expect(four[3].midY < four[0].midY)
}

@Test func mainShareDistributesRemainingColumnsAndRowsEvenly() {
    for layout in [TilingLayout.columns, .rows] {
        var settings = TilingScreenSettings()
        settings.layout = layout; settings.capacity = 3; settings.gap = 12; settings.mainShare = 0.6
        let display = CGRect(x: 100, y: -240, width: 2560, height: 1440)
        let frames = TilingGeometry.frames(in: display, settings: settings, count: 3)
        let lengths = frames.map { layout == .columns ? $0.width : $0.height }
        #expect(abs(lengths[0] / lengths.reduce(0, +) - 0.6) < 0.001)
        #expect(abs(lengths[1] - lengths[2]) < 0.001)
        settings.mainShare = 0.5
        let equal = TilingGeometry.frames(in: display, settings: settings, count: 3)
        #expect(abs((layout == .columns ? equal[0].width - equal[1].width : equal[0].height - equal[1].height)) < 0.001)
    }
}

@Test func portraitAndUltrawideSideAdaptToTheDisplay() {
    var settings = TilingScreenSettings()
    settings.layout = .side; settings.capacity = 5
    let portrait = CGRect(x: -1080, y: 100, width: 1080, height: 1920)
    let vertical = TilingGeometry.frames(in: portrait, settings: settings, count: 5)
    #expect(vertical.count == 5)
    #expect(vertical[0].width == portrait.width - 16)
    #expect(vertical.dropFirst().allSatisfy { $0.maxY < vertical[0].minY })
    #expect(vertical[1].minX < vertical[2].minX)
    let wide = CGRect(x: 0, y: -150, width: 3440, height: 1440)
    let horizontal = TilingGeometry.frames(in: wide, settings: settings, count: 5)
    #expect(horizontal.count == 5)
    #expect(horizontal[0].height == wide.height - 16)
    #expect(horizontal[1].height == horizontal[0].height)
    #expect(horizontal[2].width < horizontal[1].width)
    #expect(horizontal[2].minX == horizontal[4].minX)
    #expect(horizontal[2].minY > horizontal[4].minY)
    settings.layout = .columns
    let columns = TilingGeometry.frames(in: portrait, settings: settings, count: 5)
    #expect(columns.count == 3)
    #expect(columns.allSatisfy { $0.width == portrait.width - 16 })
}

@Test func reservedEdgesRespectAppKitCoordinatesAndClampToUsableSpace() {
    let frame = CGRect(x: -1600, y: -200, width: 1600, height: 1000)
    var settings = TilingScreenSettings()
    settings.reservedSpace = 100
    for edge in TilingReservedEdge.allCases {
        settings.reservedEdge = edge
        let area = TilingGeometry.workArea(in: frame, settings: settings)
        switch edge {
        case .none: #expect(area == frame)
        case .left: #expect(area.minX == frame.minX + 100 && area.maxX == frame.maxX)
        case .right: #expect(area.maxX == frame.maxX - 100 && area.minX == frame.minX)
        case .top: #expect(area.maxY == frame.maxY - 100 && area.minY == frame.minY)
        case .bottom: #expect(area.minY == frame.minY + 100 && area.maxY == frame.maxY)
        }
    }
    settings.reservedSpace = 10000
    let small = CGRect(x: 0, y: 0, width: 200, height: 100)
    #expect(TilingGeometry.workArea(in: small, settings: settings).height == 50)
    #expect(TilingGeometry.frames(in: .zero, settings: settings, count: 3).isEmpty)
}

@Test func directionalNeighborsFollowVisualPositionRatherThanClockwiseIndex() {
    var settings = TilingScreenSettings()
    settings.capacity = 4
    let frames = TilingGeometry.frames(in: tilingLandscape, settings: settings, count: 4)
    #expect(TilingGeometry.neighbor(of: 0, direction: .right, frames: frames) == 1)
    #expect(TilingGeometry.neighbor(of: 0, direction: .down, frames: frames) == 3)
    #expect(TilingGeometry.neighbor(of: 2, direction: .left, frames: frames) == 3)
    #expect(TilingGeometry.neighbor(of: 2, direction: .up, frames: frames) == 1)
    #expect(TilingGeometry.neighbor(of: 0, direction: .left, frames: frames) == nil)
    #expect(TilingGeometry.neighbor(of: 99, direction: .right, frames: frames) == nil)
}

@Test func tilingPreferencesReadOlderAndMalformedFieldsWithoutEnablingTools() throws {
    let old = try JSONDecoder().decode(TilingPreferences.self, from: Data("{}".utf8))
    #expect(!old.enabled)
    #expect(old.stackOverflow && old.quickActions && old.keyboardEnabled)
    #expect(!old.focusFollowsMouse && !old.noPeek)
    #expect(old.borderWidth == 3 && old.dimAmount == 0.5 && old.blurInactive)
    #expect(old.cleanSpaceColor == .graphite && old.crossDisplayOverflow == .swap)
    let json = #"{"enabled":"yes","highlight":"futureStyle","screens":{"screen":{"layout":"newLayout","capacity":30,"gap":-8,"mainShare":0.99,"reservedSpace":5000}},"excludedApps":["/Applications/Notes.app","/Applications/Notes.app","relative.app"]}"#
    let decoded = try JSONDecoder().decode(TilingPreferences.self, from: Data(json.utf8))
    #expect(!decoded.enabled && decoded.highlight == .active)
    #expect(decoded.screens["screen"]?.layout == .grid)
    #expect(decoded.screens["screen"]?.capacity == 5)
    #expect(decoded.screens["screen"]?.gap == 0)
    #expect(decoded.screens["screen"]?.mainShare == 0.75)
    #expect(decoded.screens["screen"]?.reservedSpace == 300)
    #expect(decoded.excludedApps == ["/Applications/Notes.app"])
}

@Test func tilingAppearancePreferencesClampCorruptionAndRoundTrip() throws {
    let json = #"{"borderWidth":200,"dimAmount":-1,"blurInactive":false,"cleanSpaceColor":"futureColor","crossDisplayOverflow":"futureMode"}"#
    let decoded = try JSONDecoder().decode(TilingPreferences.self, from: Data(json.utf8))
    #expect(decoded.borderWidth == 6 && decoded.dimAmount == 0.1)
    #expect(!decoded.blurInactive && decoded.cleanSpaceColor == .graphite && decoded.crossDisplayOverflow == .swap)
    var settings = TilingPreferences()
    settings.borderWidth = .nan; settings.dimAmount = .infinity
    #expect(settings.validated.borderWidth == 3 && settings.validated.dimAmount == 0.5)
    settings = settings.validated
    settings.cleanSpaceColor = .mist; settings.crossDisplayOverflow = .stack
    #expect(try JSONDecoder().decode(TilingPreferences.self, from: JSONEncoder().encode(settings)) == settings)
}

@Test func tilingSettingsRoundTripPerStableDisplayWithoutWindowData() throws {
    var preferences = TilingPreferences()
    var settings = TilingScreenSettings()
    settings.layout = .side; settings.capacity = 4; settings.mainShare = 0.6
    settings.reservedEdge = .right; settings.reservedSpace = 80
    preferences.screens["stable-display-uuid"] = settings
    preferences.enabled = true; preferences.highlight = .glow
    let name = "DeskWispTilingTests.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: name)!
    defer { defaults.removePersistentDomain(forName: name) }
    defaults.set(try JSONEncoder().encode(preferences), forKey: TilingPreferences.key)
    #expect(TilingPreferences.load(from: defaults) == preferences)
    #expect(preferences.screens["another-display"] == nil)
    #expect(!String(data: try JSONEncoder().encode(preferences), encoding: .utf8)!.contains("window"))
}

private func tilingWindow(_ id: UInt32, pid: Int32 = 77) -> WindowReference { WindowReference(id: id, pid: pid) }

@Test func overflowJoinsActiveTileAndClosingFrontPromotesWithoutMovingOtherTiles() {
    let windows = (1...5).map { tilingWindow(UInt32($0)) }
    var assignment = TilingAssignment()
    assignment.reconcile(Array(windows.prefix(3)), capacity: 3, active: windows[0], stackOverflow: true)
    assignment.reconcile(Array(windows.prefix(4)), capacity: 3, active: windows[0], stackOverflow: true)
    #expect(assignment.stacks == [[windows[3], windows[0]], [windows[1]], [windows[2]]])
    assignment.reconcile(windows, capacity: 3, active: windows[3], stackOverflow: true)
    #expect(assignment.stacks[0] == [windows[4], windows[3], windows[0]])
    assignment.reconcile(Array(windows.prefix(4)), capacity: 3, active: windows[3], stackOverflow: true)
    #expect(assignment.visible == [windows[3], windows[1], windows[2]])
    #expect(assignment.windows.count == Set(assignment.windows).count)
}

@Test func reducingAndRaisingCapacityRetainsAllWindowIdentities() {
    let windows = (1...5).map { tilingWindow(UInt32($0)) }
    var assignment = TilingAssignment()
    assignment.reconcile(windows, capacity: 5, active: windows[0], stackOverflow: true)
    assignment.reconcile(windows, capacity: 3, active: windows[0], stackOverflow: true)
    #expect(assignment.stacks == [[windows[0]], [windows[1]], [windows[2], windows[3], windows[4]]])
    assignment.reconcile(windows, capacity: 5, active: windows[0], stackOverflow: true)
    #expect(assignment.visible.prefix(3) == windows.prefix(3))
    #expect(Set(assignment.windows) == Set(windows))
    #expect(assignment.stacks.allSatisfy { $0.count == 1 })
}

@Test func stackCyclesAndSwapsOnlyShowingWindows() {
    let windows = (1...4).map { tilingWindow(UInt32($0)) }
    var assignment = TilingAssignment()
    assignment.reconcile(Array(windows.prefix(3)), capacity: 3, active: windows[0], stackOverflow: true)
    assignment.reconcile(windows, capacity: 3, active: windows[0], stackOverflow: true)
    #expect(assignment.cycle(tile: 0) == windows[0])
    #expect(assignment.cycle(tile: 0, forward: false) == windows[3])
    let swapped = assignment.swap(windows[3], withTile: 1)
    #expect(swapped)
    #expect(assignment.stacks == [[windows[1], windows[0]], [windows[3]], [windows[2]]])
    let promoted = assignment.promoteToMain(windows[2])
    #expect(promoted)
    #expect(assignment.stacks == [[windows[2], windows[0]], [windows[3]], [windows[1]]])
    let activated = assignment.activate(windows[0])
    #expect(activated)
    #expect(assignment.stacks[0] == [windows[0], windows[2]])
    let missing = assignment.swap(tilingWindow(99), withTile: 0)
    #expect(!missing)
    #expect(assignment.cycle(tile: 9) == nil)
}

@Test func floatingOverflowWaitsForAvailableTileAndDuplicatesNeverReuseAWindow() {
    let first = tilingWindow(1), second = tilingWindow(2), third = tilingWindow(3)
    var assignment = TilingAssignment()
    assignment.reconcile([first, second, third, first], capacity: 2, active: first, stackOverflow: false)
    #expect(assignment.visible == [first, second])
    #expect(assignment.floating == [third])
    assignment.reconcile([first, third], capacity: 2, active: first, stackOverflow: false)
    #expect(assignment.visible == [first, third])
    #expect(assignment.floating.isEmpty)
    // A reused window number in a different process is a different window.
    let reused = tilingWindow(1, pid: 88)
    assignment.reconcile([first, reused], capacity: 2, active: first, stackOverflow: true)
    #expect(assignment.visible == [first, reused])
    assignment.reconcile([], capacity: 2, active: nil, stackOverflow: true)
    #expect(assignment.windows.isEmpty)
}

@Test func deliberatelyStackedWindowsStayTogetherUntilCapacityOrMembershipChanges() {
    let windows = (1...3).map { tilingWindow(UInt32($0)) }
    var assignment = TilingAssignment()
    assignment.reconcile(windows, capacity: 3, active: windows[0], stackOverflow: true)
    let stacked = assignment.stack(windows[1], inTile: 0)
    #expect(stacked)
    assignment.reconcile(windows, capacity: 3, active: windows[1], stackOverflow: true)
    #expect(assignment.stacks == [[windows[1], windows[0]], [windows[2]]])
    assignment.reconcile(Array(windows.prefix(2)), capacity: 3, active: windows[1], stackOverflow: true)
    #expect(assignment.visible == [windows[1], windows[0]])
}

@Test func restoringExplicitStacksKeepsMembershipAndRemovesDuplicateIdentities() {
    let windows = (1...4).map { tilingWindow(UInt32($0)) }
    var assignment = TilingAssignment(stacks: [[windows[0], windows[1]], [], [windows[2], windows[3], windows[0]]])
    #expect(assignment.stacks == [[windows[0], windows[1]], [windows[2], windows[3]]])
    assignment.reconcile(windows, capacity: 3, active: windows[0], stackOverflow: true)
    #expect(assignment.stacks == [[windows[0], windows[1]], [windows[2], windows[3]]])
    assignment.restore(stacks: [[windows[3]], [windows[2], windows[1]], [windows[0]]])
    #expect(assignment.stacks == [[windows[3]], [windows[2], windows[1]], [windows[0]]])
}

@Test func loweringCapacityKeepsTheFocusedOverflowWindowOnTop() {
    let windows = (1...4).map { tilingWindow(UInt32($0)) }
    var assignment = TilingAssignment(stacks: windows.map { [$0] })
    assignment.reconcile(windows, capacity: 2, active: windows[3], stackOverflow: true)
    #expect(assignment.visible == [windows[0], windows[3]])
    #expect(Set(assignment.windows) == Set(windows))
}

@Test func temporaryResizeRatiosCanShrinkEitherSideWithoutChangingEqualDefaults() {
    var settings = TilingScreenSettings()
    settings.layout = .columns; settings.capacity = 3; settings.mainShare = 0.3
    let frames = TilingGeometry.frames(in: tilingLandscape, settings: settings, count: 3)
    #expect(abs(frames[0].width / frames.map(\.width).reduce(0, +) - 0.3) < 0.001)
    settings.mainShare = 0.9
    #expect(settings.validated.mainShare == 0.75)
    settings.mainShare = -1
    #expect(settings.validated.mainShare == 0.25)
}

@Test func knownMinimumsMoveColumnSplitLinesOnlyWhenNeeded() throws {
    var settings = TilingScreenSettings()
    settings.layout = .columns; settings.capacity = 3
    let minimums = [CGSize(width: 800, height: 400), CGSize(width: 900, height: 400), CGSize(width: 100, height: 400)]
    let fitted = try #require(TilingGeometry.fittedFrames(in: tilingLandscape, settings: settings, minimums: minimums))
    #expect(fitted.count == 3)
    for (frame, minimum) in zip(fitted, minimums) {
        #expect(frame.width + 0.001 >= minimum.width && frame.height + 0.001 >= minimum.height)
    }
    #expect(abs(fitted[1].minX - fitted[0].maxX - 8) < 0.001)
    #expect(abs(fitted[2].minX - fitted[1].maxX - 8) < 0.001)
    #expect(fitted[0].minX == tilingLandscape.minX + 8)
    #expect(fitted[2].maxX == tilingLandscape.maxX - 8)
    let small = Array(repeating: CGSize(width: 100, height: 80), count: 3)
    #expect(TilingGeometry.fittedFrames(in: tilingLandscape, settings: settings, minimums: small) == TilingGeometry.frames(in: tilingLandscape, settings: settings, count: 3))
    let impossible = Array(repeating: CGSize(width: 800, height: 400), count: 3)
    #expect(TilingGeometry.fittedFrames(in: tilingLandscape, settings: settings, minimums: impossible) == nil)
}

@Test func minimumFittingRespectsSpanningMainWindowAndRightStackHeights() throws {
    var settings = TilingScreenSettings()
    settings.layout = .side; settings.capacity = 4
    let minimums = [CGSize(width: 1100, height: 900), CGSize(width: 500, height: 450),
                    CGSize(width: 500, height: 300), CGSize(width: 500, height: 200)]
    let fitted = try #require(TilingGeometry.fittedFrames(in: tilingLandscape, settings: settings, minimums: minimums))
    for (frame, minimum) in zip(fitted, minimums) {
        #expect(frame.width + 0.001 >= minimum.width && frame.height + 0.001 >= minimum.height)
    }
    #expect(fitted[0].height == tilingLandscape.height - 16)
    #expect(fitted[1].maxY == fitted[0].maxY)
    #expect(fitted[3].minY == fitted[0].minY)
    #expect(abs(fitted[1].minY - fitted[2].maxY - 8) < 0.001)
    #expect(abs(fitted[2].minY - fitted[3].maxY - 8) < 0.001)
    #expect(fitted[1].minX == fitted[3].minX)
    for i in fitted.indices {
        for j in fitted.indices where i != j { #expect(!fitted[i].intersects(fitted[j])) }
    }
}

@Test func minimumFittingRejectsInvalidMinimumsAndRespectsReservedEdge() throws {
    var settings = TilingScreenSettings()
    settings.layout = .grid; settings.capacity = 4
    settings.reservedEdge = .left; settings.reservedSpace = 80
    let minimums = [CGSize(width: 1050, height: 600), CGSize(width: 500, height: 600),
                    CGSize(width: 500, height: 300), CGSize(width: 1050, height: 300)]
    let fitted = try #require(TilingGeometry.fittedFrames(in: tilingLandscape, settings: settings, minimums: minimums))
    #expect(fitted[0].minX == tilingLandscape.minX + 80 + 8)
    #expect(fitted[0].height >= 600 && fitted[1].height >= 600)
    #expect(fitted[0].minY == fitted[1].minY)
    #expect(fitted[2].maxY == fitted[3].maxY)
    #expect(TilingGeometry.fittedFrames(in: tilingLandscape, settings: settings, minimums: [CGSize(width: CGFloat.nan, height: 100)]) == nil)
    #expect(TilingGeometry.fittedFrames(in: tilingLandscape, settings: settings, minimums: []) == nil)
}
