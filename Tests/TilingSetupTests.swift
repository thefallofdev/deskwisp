import Testing
import Foundation
#if SWIFT_PACKAGE
@testable import DeskWispCore
#endif

@Test func savedSetupsContainOnlyAppPathsAndDisplayLayouts() throws {
    let display = TilingSetupDisplay(id: "stable-screen", name: "External display", settings: TilingScreenSettings(),
        tiles: [["/Applications/Browser.app", "/Applications/Browser.app"], ["/System/Applications/Notes.app"]])
    let setup = TilingSetup(name: "Writing", displays: [display])
    #expect(setup.appCount == 2)
    let data = try JSONEncoder().encode([setup])
    let object = try #require(JSONSerialization.jsonObject(with: data) as? [[String: Any]])
    #expect(Set(object[0].keys) == ["id", "name", "displays"])
    let displayObject = try #require(object[0]["displays"] as? [[String: Any]])
    #expect(Set(displayObject[0].keys) == ["id", "name", "settings", "tiles"])
    let name = "DeskWispSetupTests.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: name)!
    defer { defaults.removePersistentDomain(forName: name) }
    defaults.set(data, forKey: TilingSetup.key)
    #expect(TilingSetup.load(from: defaults) == [setup])
}

@Test func malformedOrAmbiguousSavedSetupsAreNotRestored() throws {
    let display = TilingSetupDisplay(id: "stable-screen", name: "External display", settings: TilingScreenSettings(), tiles: [["/Applications/Browser.app"]])
    let valid = TilingSetup(name: "Writing", displays: [display])
    var duplicateDisplay = valid; duplicateDisplay.id = UUID(); duplicateDisplay.displays.append(display)
    var blank = valid; blank.id = UUID(); blank.name = "  "
    var invalidApp = valid; invalidApp.id = UUID(); invalidApp.displays[0].tiles = [["relative-path.app"]]
    var noDisplays = valid; noDisplays.id = UUID(); noDisplays.displays = []
    var emptyTile = valid; emptyTile.id = UUID(); emptyTile.displays[0].tiles = [[]]
    let name = "DeskWispSetupTests.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: name)!
    defer { defaults.removePersistentDomain(forName: name) }
    defaults.set(try JSONEncoder().encode([valid, valid, duplicateDisplay, blank, invalidApp, noDisplays, emptyTile]), forKey: TilingSetup.key)
    #expect(TilingSetup.load(from: defaults) == [valid])
    defaults.set(Data("corrupt".utf8), forKey: TilingSetup.key)
    #expect(TilingSetup.load(from: defaults).isEmpty)
}

@Test func legacySetupMigrationDoesNotInventDesktopIdentities() throws {
    let legacy = TilingSetup(name: "Legacy", displays: [.init(id: "display", name: "Display", settings: .init(), tiles: [["/Applications/Browser.app"]])])
    let decoded = try JSONDecoder().decode(TilingSetup.self, from: JSONEncoder().encode(legacy))
    #expect(decoded.displays[0].desktops == nil)
    #expect(decoded.desktopCount == 0)
    #expect(decoded.windowCount == 1)
    #expect(decoded.allAppPaths == ["/Applications/Browser.app"])
}

@Test func desktopMergePreservesOtherDesktopsAndLegacyEntries() throws {
    let firstID = UUID().uuidString, secondID = UUID().uuidString
    let first = TilingSetupDesktop(id: firstID, ordinal: 1, settings: .init(), tiles: [["/Applications/Browser.app"]], verifiedVisibleCapture: true)
    let second = TilingSetupDesktop(id: secondID, ordinal: 2, settings: .init(), tiles: [["/Applications/Editor.app"]], verifiedVisibleCapture: true)
    let display = TilingSetupDisplay(id: "display", name: "Display", settings: .init(), tiles: [["/Applications/Legacy.app"]], desktops: [first, second])
    let replacement = TilingSetupDesktop(id: firstID, ordinal: 1, settings: .init(), tiles: [], normalizedFrames: [], verifiedVisibleCapture: true)
    let merged = display.merging(desktops: [replacement])
    #expect(merged.desktops == [replacement, second])
    #expect(merged.tiles == display.tiles)
    #expect(merged.allAppPaths == ["/Applications/Editor.app"])
    let setup = TilingSetup(name: "Whole desk", displays: [merged])
    let name = "DeskWispSetupTests.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: name)!
    defer { defaults.removePersistentDomain(forName: name) }
    defaults.set(try JSONEncoder().encode([setup]), forKey: TilingSetup.key)
    #expect(TilingSetup.load(from: defaults) == [setup])
    #expect(setup.desktopCount == 2)
    #expect(setup.windowCount == 1)
}

@Test func desktopSetupRejectsInvalidIdentityAndFrameCounts() throws {
    let frame = try #require(TilingSetupFrame(frame: CGRect(x: 8, y: 8, width: 984, height: 784), in: CGRect(x: 0, y: 0, width: 1000, height: 800)))
    let desktop = TilingSetupDesktop(id: UUID().uuidString, ordinal: 1, settings: .init(), tiles: [["/Applications/Browser.app"]], normalizedFrames: [frame], verifiedVisibleCapture: true)
    let valid = TilingSetup(name: "Desk", displays: [.init(id: "display", name: "Display", settings: .init(), tiles: [], desktops: [desktop])])
    var nativeDefault = valid; nativeDefault.id = UUID(); nativeDefault.displays[0].desktops?[0].id = TilingDesktopIdentity.nativeDefault
    var missingIdentity = valid; missingIdentity.id = UUID(); missingIdentity.displays[0].desktops?[0].id = "123"
    var duplicate = valid; duplicate.id = UUID(); duplicate.displays[0].desktops?.append(desktop)
    var noFrame = valid; noFrame.id = UUID(); noFrame.displays[0].desktops?[0].normalizedFrames = []
    var badFrame = valid; badFrame.id = UUID(); badFrame.displays[0].desktops?[0].normalizedFrames?[0].width = 2
    var noOrdinal = valid; noOrdinal.id = UUID(); noOrdinal.displays[0].desktops?[0].ordinal = 0
    let name = "DeskWispSetupTests.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: name)!
    defer { defaults.removePersistentDomain(forName: name) }
    defaults.set(try JSONEncoder().encode([valid, nativeDefault, missingIdentity, duplicate, noFrame, badFrame, noOrdinal]), forKey: TilingSetup.key)
    #expect(TilingSetup.load(from: defaults) == [valid, nativeDefault])
}

@Test func olderUnverifiedDesktopSnapshotsRetainTheirDataWithoutClaimingWindowCoverage() throws {
    let desktop = TilingSetupDesktop(id: UUID().uuidString, ordinal: 1, settings: .init(), tiles: [["/Applications/Browser.app"]])
    let setup = TilingSetup(name: "Old capture", displays: [.init(id: "display", name: "Display", settings: .init(), tiles: [["/Applications/Legacy.app"]], desktops: [desktop])])
    var object = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(setup)) as? [String: Any])
    var displays = try #require(object["displays"] as? [[String: Any]])
    var sections = try #require(displays[0]["desktops"] as? [[String: Any]])
    sections[0].removeValue(forKey: "verifiedVisibleCapture")
    displays[0]["desktops"] = sections; object["displays"] = displays
    let decoded = try JSONDecoder().decode(TilingSetup.self, from: JSONSerialization.data(withJSONObject: object))
    #expect(decoded.displays[0].desktops?[0].verifiedVisibleCapture == false)
    #expect(decoded.displays[0].desktops?[0].tiles == desktop.tiles)
    #expect(decoded.displays[0].tiles == setup.displays[0].tiles)
    #expect(decoded.desktopCount == 0)
    #expect(decoded.unverifiedDesktopCount == 1)
    #expect(decoded.windowCount == 0)
    #expect(decoded.appCount == 0)
    #expect(decoded.needsDesktopVerification)
}

@Test func setupFramesRoundTripNegativeMonitorCoordinatesAndRejectOverflow() throws {
    let area = CGRect(x: -1920, y: -200, width: 1920, height: 1080)
    let actual = CGRect(x: -1912, y: -192, width: 940, height: 1064)
    let normalized = try #require(TilingSetupFrame(frame: actual, in: area))
    #expect(normalized.frame(in: area) == actual)
    let destination = CGRect(x: 0, y: 0, width: 1920, height: 1080)
    #expect(normalized.frame(in: destination) == CGRect(x: 8, y: 8, width: 940, height: 1064))
    #expect(TilingSetupFrame(frame: actual.offsetBy(dx: -20, dy: 0), in: area) == nil)
    #expect(TilingSetupFrame(frame: actual, in: .zero) == nil)
    var invalid = normalized; invalid.x = .nan
    #expect(invalid.frame(in: area) == nil)
}
