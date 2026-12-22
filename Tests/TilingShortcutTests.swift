import Testing
import Cocoa
#if SWIFT_PACKAGE
@testable import DeskWispCore
#endif

@Test func tilingShortcutsPreserveScreenshotsSpacesAndOrdinaryTyping() {
    let reserved: [TilingShortcut] = [
        .init(keyCode: 20, flags: [.command, .shift]),
        .init(keyCode: 21, flags: [.command, .shift, .control]),
        .init(keyCode: 23, flags: [.command, .shift]),
        .init(keyCode: 123, flags: [.control, .option, .command]),
        .init(keyCode: 124, flags: [.control, .option, .command]),
        .init(keyCode: 0, flags: []),
        .init(keyCode: 0, flags: [.shift]),
        .init(keyCode: 48, flags: [.command]),
        .init(keyCode: 49, flags: [.command])
    ]
    #expect(reserved.allSatisfy { !$0.isValid })
    #expect(TilingShortcut(keyCode: 123, flags: [.control, .option]).isValid)
    #expect(TilingShortcut(keyCode: 48, flags: [.option]).isValid)
    #expect(TilingShortcut(keyCode: 122, flags: []).isValid)
    #expect(TilingShortcutBinding.defaults.allSatisfy { $0.shortcut?.isValid == true })
}

@Test func tilingShortcutEditingRejectsDuplicatesAndAllowsDisabling() {
    var settings = TilingShortcutPreferences()
    let focus = settings.bindings.first { $0.command == .focus }?.shortcut
    #expect(settings.problem(for: focus, replacing: .retile) != nil)
    let duplicateAccepted = settings.set(focus, for: .retile)
    let disabled = settings.set(nil, for: .focus)
    let reassigned = settings.set(focus, for: .retile)
    #expect(!duplicateAccepted)
    #expect(disabled)
    #expect(reassigned)
    #expect(settings.bindings.first { $0.command == .focus }?.shortcut == nil)
}

@Test func tilingShortcutsLeaveCustomizedScreenshotsAvailable() {
    let screenshot = ScreenshotBinding(kind: .region,
                                       shortcut: .init(modifiers: .controlOption, digit: 0), output: .clipboard)
    let reset = TilingShortcut(keyCode: 29, flags: [.control, .option])
    let extraShift = TilingShortcut(keyCode: 29, flags: [.control, .option, .shift])
    #expect(TilingShortcutPreferences.conflictsWithScreenshot(reset, bindings: [screenshot]))
    #expect(!TilingShortcutPreferences.conflictsWithScreenshot(extraShift, bindings: [screenshot]))
    var settings = TilingShortcutPreferences()
    let conflictAccepted = settings.set(reset, for: .resetSize, screenshotBindings: [screenshot])
    let distinctAccepted = settings.set(extraShift, for: .resetSize, screenshotBindings: [screenshot])
    #expect(!conflictAccepted)
    #expect(distinctAccepted)
}

@Test func tilingShortcutPersistenceRetainsOffAndDiscardsUnsafeBindings() throws {
    let domain = "DeskWisp.TilingShortcutTests.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: domain))
    defer { defaults.removePersistentDomain(forName: domain) }
    var settings = TilingShortcutPreferences()
    settings.enabled = false
    let disabled = settings.set(nil, for: .focus)
    #expect(disabled)
    let duplicate = try #require(settings.bindings.first { $0.command == .retile }?.shortcut)
    settings.bindings = [
        .init(command: .focus, shortcut: nil),
        .init(command: .retile, shortcut: duplicate),
        .init(command: .grow, shortcut: duplicate),
        .init(command: .swapLeft, shortcut: .init(keyCode: 123, flags: [.control, .option, .command]))
    ]
    settings.save(to: defaults)
    let restored = TilingShortcutPreferences.load(from: defaults)
    #expect(!restored.enabled)
    #expect(restored.bindings.count == TilingCommand.allCases.count)
    #expect(restored.bindings.first { $0.command == .focus }?.shortcut == nil)
    #expect(restored.bindings.first { $0.command == .grow }?.shortcut == nil)
    #expect(restored.bindings.first { $0.command == .swapLeft }?.shortcut == nil)
    let active = restored.bindings.compactMap(\.shortcut)
    #expect(Set(active).count == active.count)
    #expect(active.allSatisfy { $0.isValid })
}

@Test func shortcutsForRemovedCommandsDoNotResetTheOthers() throws {
    let domain = "DeskWisp.TilingShortcutTests.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: domain))
    defer { defaults.removePersistentDomain(forName: domain) }
    let json = #"{"enabled":true,"bindings":[{"command":"noPeek","shortcut":{"keyCode":2,"modifiers":6144}},{"command":"retile","shortcut":{"keyCode":40,"modifiers":6144}},{"command":"cleanSpace"},{"command":"focus"}]}"#
    defaults.set(Data(json.utf8), forKey: TilingShortcutPreferences.key)
    let restored = TilingShortcutPreferences.load(from: defaults)
    #expect(restored.bindings.first { $0.command == .retile }?.shortcut == TilingShortcut(keyCode: 40, modifiers: 6144))
    #expect(restored.bindings.first { $0.command == .focus }?.shortcut == nil)
    #expect(restored.bindings.count == TilingCommand.allCases.count)
}
