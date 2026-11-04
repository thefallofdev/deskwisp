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
