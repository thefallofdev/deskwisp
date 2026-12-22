import Foundation
import Testing
#if SWIFT_PACKAGE
@testable import DeskWispCore
#endif

private func sample() -> SettingsFile {
    var mouse = Preferences(); mouse.scrollSpeed = 1.4
    var tiling = TilingPreferences(); tiling.excludedApps = ["/Applications/Example.app"]
    var shortcuts = TilingShortcutPreferences(); _ = shortcuts.set(nil, for: .focus)
    return SettingsFile(mouse: mouse, tiling: tiling, shortcuts: shortcuts)
}

@Test func settingsFileKeepsEverySetting() throws {
    let file = sample()
    #expect(try SettingsFile.read(file.encoded()) == file)
}

@Test func settingsFilesFromBeforeDesksStillOpen() throws {
    var object = try #require(JSONSerialization.jsonObject(with: sample().encoded()) as? [String: Any])
    object["deskwispSettings"] = 1; object["setups"] = [["name": "Old desk", "displays": []]]
    let read = try SettingsFile.read(JSONSerialization.data(withJSONObject: object))
    #expect(read.mouse == sample().mouse && read.tiling == sample().tiling)
}

@Test func settingsFileRejectsOtherFilesAndNewerVersions() throws {
    #expect(throws: SettingsFile.Problem.self) { try SettingsFile.read(Data("{\"name\":1}".utf8)) }
    var newer = sample(); newer.deskwispSettings = SettingsFile.currentVersion + 1
    let data = try newer.encoded()
    #expect(throws: SettingsFile.Problem.self) { try SettingsFile.read(data) }
}

@Test func settingsFileCorrectsUnsafeValues() throws {
    var file = sample()
    file.mouse.scrollSpeed = 90
    file.tiling.screens["display"] = TilingScreenSettings(layout: .grid, capacity: 40, gap: 900, mainShare: 0.5)
    file.shortcuts.bindings[0].shortcut = file.shortcuts.bindings[1].shortcut
    let read = try SettingsFile.read(file.encoded())
    #expect(read.mouse.scrollSpeed == 3)
    #expect(read.tiling.screens["display"]?.capacity == 5)
    let used = read.shortcuts.bindings.compactMap(\.shortcut)
    #expect(Set(used).count == used.count)
}

@Test func retiringScreenshotsRestoresOnlyWhatDeskWispChanged() {
    let before = ScreenshotSystemSnapshot(target: "clipboard", thumbnail: false, screenshotTarget: nil)
    #expect(before.restoring(over: .applied) == before)
    #expect(before.restoring(over: .init(target: "clipboard", thumbnail: true, screenshotTarget: "file")) == nil)
    let first = ScreenshotSystemSnapshot(target: nil, thumbnail: nil, version: nil)
    let restored = first.restoring(over: .init(target: "file", thumbnail: true, screenshotTarget: "clipboard"))
    #expect(restored == .init(target: nil, thumbnail: nil, screenshotTarget: "clipboard"))
}
