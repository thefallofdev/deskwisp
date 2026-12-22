import Cocoa
import Carbon

enum TilingCommand: String, Codable, CaseIterable, Identifiable {
    case toggleTiling, retile, primary, swapLeft, swapRight, swapUp, swapDown
    case nextWindow, previousWindow, nextStack, previousStack
    case grow, shrink, resetSize, toggleFloat, alwaysFloat, focus, tabView
    case capacity1, capacity2, capacity3, capacity4, capacity5
    case undo // Last, so an existing custom shortcut keeps its keys.

    var id: String { rawValue }
    var title: String {
        switch self {
        case .toggleTiling: "Automatic tiling"
        case .retile: "Retile"
        case .undo: "Undo last move"
        case .primary: "Make primary"
        case .swapLeft: "Swap left"
        case .swapRight: "Swap right"
        case .swapUp: "Swap up"
        case .swapDown: "Swap down"
        case .nextWindow: "Next window"
        case .previousWindow: "Previous window"
        case .nextStack: "Next in stack"
        case .previousStack: "Previous in stack"
        case .grow: "Make bigger"
        case .shrink: "Make smaller"
        case .resetSize: "Reset sizes"
        case .toggleFloat: "Float or tile"
        case .alwaysFloat: "Always float this app"
        case .focus: "Focus mode"
        case .tabView: "Tab View"
        case .capacity1: "Tile 1 window"
        case .capacity2: "Tile up to 2 windows"
        case .capacity3: "Tile up to 3 windows"
        case .capacity4: "Tile up to 4 windows"
        case .capacity5: "Tile up to 5 windows"
        }
    }
}

// Carbon uses physical key codes and its own modifier mask. RegisterEventHotKey
// delivers only these combinations; no general keyboard event tap is installed.
struct TilingShortcut: Codable, Equatable, Hashable {
    var keyCode: UInt32
    var modifiers: UInt32

    static let supportedModifiers = UInt32(cmdKey | shiftKey | optionKey | controlKey)
    static let controlOption = UInt32(controlKey | optionKey)

    init(keyCode: UInt32, modifiers: UInt32) {
        self.keyCode = keyCode
        self.modifiers = modifiers
    }

    init(keyCode: UInt32, flags: NSEvent.ModifierFlags) {
        self.keyCode = keyCode
        var mask: UInt32 = 0
        if flags.contains(.command) { mask |= UInt32(cmdKey) }
        if flags.contains(.shift) { mask |= UInt32(shiftKey) }
        if flags.contains(.option) { mask |= UInt32(optionKey) }
        if flags.contains(.control) { mask |= UInt32(controlKey) }
        modifiers = mask
    }

    var title: String {
        var result = ""
        if modifiers & UInt32(controlKey) != 0 { result += "⌃" }
        if modifiers & UInt32(optionKey) != 0 { result += "⌥" }
        if modifiers & UInt32(shiftKey) != 0 { result += "⇧" }
        if modifiers & UInt32(cmdKey) != 0 { result += "⌘" }
        return result + Self.keyNames[keyCode, default: "Key \(keyCode)"]
    }

    var problem: String? {
        guard keyCode <= 127, modifiers & ~Self.supportedModifiers == 0 else { return "Choose a supported key combination." }
        let command = modifiers & UInt32(cmdKey) != 0
        let shift = modifiers & UInt32(shiftKey) != 0
        let control = modifiers & UInt32(controlKey) != 0
        let option = modifiers & UInt32(optionKey) != 0
        if command && shift && [UInt32(20), 21, 23].contains(keyCode) {
            return "⌘⇧3, ⌘⇧4 and ⌘⇧5 stay available for macOS screenshots."
        }
        if command && control && option && [UInt32(123), 124, 125, 126].contains(keyCode) {
            return "⌃⌥⌘ with an arrow stays available for DeskWisp’s instant Space switching."
        }
        if command && !control && !option && [UInt32(12), 48, 49].contains(keyCode) {
            return "Keep the macOS Quit, app switcher and Spotlight shortcuts available."
        }
        if !command && !control && !option && !Self.functionKeys.contains(keyCode) {
            return "Include Control, Option or Command so normal typing stays available."
        }
        if [UInt32(53), 51, 117, 54, 55, 56, 57, 58, 59, 60, 61, 62, 63].contains(keyCode) {
            return "Choose a letter, number, arrow or function key."
        }
        return nil
    }

    var isValid: Bool { problem == nil }

    private static let functionKeys: Set<UInt32> = [122, 120, 99, 118, 96, 97, 98, 100, 101, 109, 103, 111, 105, 107, 113, 106, 64, 79, 80, 90]
    private static let keyNames: [UInt32: String] = [
        0: "A", 1: "S", 2: "D", 3: "F", 4: "H", 5: "G", 6: "Z", 7: "X", 8: "C", 9: "V",
        11: "B", 12: "Q", 13: "W", 14: "E", 15: "R", 16: "Y", 17: "T", 18: "1", 19: "2",
        20: "3", 21: "4", 22: "6", 23: "5", 24: "=", 25: "9", 26: "7", 27: "−", 28: "8",
        29: "0", 30: "]", 31: "O", 32: "U", 33: "[", 34: "I", 35: "P", 36: "↩", 37: "L",
        38: "J", 39: "′", 40: "K", 41: ";", 42: "\\", 43: ",", 44: "/", 45: "N", 46: "M",
        47: ".", 48: "⇥", 49: "Space", 50: "`", 53: "Esc", 123: "←", 124: "→", 125: "↓", 126: "↑",
        122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6", 98: "F7", 100: "F8",
        101: "F9", 109: "F10", 103: "F11", 111: "F12", 105: "F13", 107: "F14", 113: "F15",
        106: "F16", 64: "F17", 79: "F18", 80: "F19", 90: "F20"
    ]
}

struct TilingShortcutBinding: Codable, Equatable, Identifiable {
    var command: TilingCommand
    var shortcut: TilingShortcut?
    var id: TilingCommand { command }

    static let defaults: [Self] = TilingCommand.allCases.map { command in
        let key: UInt32
        var modifiers = TilingShortcut.controlOption
        switch command {
        case .toggleTiling: key = 17
        case .retile: key = 15
        case .undo: key = 32
        case .primary: key = 36
        case .swapLeft: key = 123
        case .swapRight: key = 124
        case .swapUp: key = 126
        case .swapDown: key = 125
        case .nextWindow: key = 30
        case .previousWindow: key = 33
        case .nextStack: key = 50
        case .previousStack: key = 50; modifiers |= UInt32(shiftKey)
        case .grow: key = 24
        case .shrink: key = 27
        case .resetSize: key = 29
        case .toggleFloat: key = 3
        case .alwaysFloat: key = 3; modifiers |= UInt32(shiftKey)
        case .focus: key = 6
        case .tabView: key = 48; modifiers = UInt32(optionKey)
        case .capacity1: key = 18; modifiers |= UInt32(cmdKey)
        case .capacity2: key = 19; modifiers |= UInt32(cmdKey)
        case .capacity3: key = 20; modifiers |= UInt32(cmdKey)
        case .capacity4: key = 21; modifiers |= UInt32(cmdKey)
        case .capacity5: key = 23; modifiers |= UInt32(cmdKey)
        }
        return Self(command: command, shortcut: TilingShortcut(keyCode: key, modifiers: modifiers))
    }
}

struct TilingShortcutPreferences: Codable, Equatable {
    var enabled = true
    var bindings = TilingShortcutBinding.defaults
    static let key = "TilingShortcuts.v1"

    func problem(for shortcut: TilingShortcut?, replacing command: TilingCommand,
                 screenshotBindings: [ScreenshotBinding] = []) -> String? {
        guard let shortcut else { return nil }
        if let problem = shortcut.problem { return problem }
        if let existing = bindings.first(where: { $0.command != command && $0.shortcut == shortcut }) {
            return "\(shortcut.title) already controls \(existing.command.title.lowercased())."
        }
        if Self.conflictsWithScreenshot(shortcut, bindings: screenshotBindings) {
            return "\(shortcut.title) already controls a DeskWisp screenshot. Choose different keys."
        }
        return nil
    }

    @discardableResult mutating func set(_ shortcut: TilingShortcut?, for command: TilingCommand,
                                        screenshotBindings: [ScreenshotBinding] = []) -> Bool {
        guard problem(for: shortcut, replacing: command, screenshotBindings: screenshotBindings) == nil,
              let index = bindings.firstIndex(where: { $0.command == command }) else { return false }
        bindings[index].shortcut = shortcut
        return true
    }

    static func conflictsWithScreenshot(_ shortcut: TilingShortcut, bindings: [ScreenshotBinding]) -> Bool {
        bindings.contains { binding in
            guard binding.shortcut.isValid, binding.shortcut.code == Int64(shortcut.keyCode) else { return false }
            let flags = binding.shortcut.modifiers.flags
            var modifiers: UInt32 = 0
            if flags.contains(.maskCommand) { modifiers |= UInt32(cmdKey) }
            if flags.contains(.maskShift) { modifiers |= UInt32(shiftKey) }
            if flags.contains(.maskAlternate) { modifiers |= UInt32(optionKey) }
            if flags.contains(.maskControl) { modifiers |= UInt32(controlKey) }
            return modifiers == shortcut.modifiers
        }
    }

    static func load(from defaults: UserDefaults = .standard) -> Self {
        guard let data = defaults.data(forKey: key), let saved = try? JSONDecoder().decode(Self.self, from: data) else { return Self() }
        var result = Self()
        result.enabled = saved.enabled
        // Corrupt or older files cannot duplicate registrations or erase new commands.
        var used: Set<TilingShortcut> = []
        result.bindings = TilingShortcutBinding.defaults.map { original in
            var binding = original
            if let entry = saved.bindings.first(where: { $0.command == original.command }) { binding.shortcut = entry.shortcut }
            if let shortcut = binding.shortcut {
                if !shortcut.isValid || !used.insert(shortcut).inserted { binding.shortcut = nil }
            }
            return binding
        }
        return result
    }

    func save(to defaults: UserDefaults = .standard) {
        guard let data = try? JSONEncoder().encode(self) else { return }
        defaults.set(data, forKey: Self.key)
    }
}

extension TilingShortcutPreferences {
    private enum CodingKeys: String, CodingKey { case enabled, bindings }
    // Saved settings can name commands this version no longer has. Skip those
    // alone, so every other custom shortcut survives an update.
    private struct SavedBinding: Decodable {
        let value: TilingShortcutBinding?
        init(from decoder: Decoder) throws { value = try? TilingShortcutBinding(from: decoder) }
    }
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        enabled = try values.decode(Bool.self, forKey: .enabled)
        bindings = try values.decode([SavedBinding].self, forKey: .bindings).compactMap(\.value)
    }
}

@MainActor final class TilingShortcutManager {
    private var handler: EventHandlerRef?
    private var registrations: [EventHotKeyRef] = []
    private var commands: [UInt32: TilingCommand] = [:]
    private var pressed: Set<UInt32> = []
    private var onCommand: ((TilingCommand) -> Void)?
    private var currentBindings: [TilingShortcutBinding] = []
    private var currentScreenshotBindings: [ScreenshotBinding] = []
    private var currentProblems: [String] = []
    private let signature: OSType = 0x4457544C // DWTL

    @discardableResult func start(bindings: [TilingShortcutBinding], screenshotBindings: [ScreenshotBinding] = [],
                                 onCommand: @escaping (TilingCommand) -> Void) -> [String] {
        if handler != nil, currentBindings == bindings, currentScreenshotBindings == screenshotBindings {
            self.onCommand = onCommand
            return currentProblems
        }
        stop()
        self.onCommand = onCommand
        var eventTypes = [EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed)),
                          EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyReleased))]
        let result = InstallEventHandler(GetApplicationEventTarget(), { _, event, context in
            guard let event, let context else { return OSStatus(eventNotHandledErr) }
            var identifier = EventHotKeyID()
            guard GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
                                    MemoryLayout<EventHotKeyID>.size, nil, &identifier) == noErr else { return OSStatus(eventNotHandledErr) }
            return MainActor.assumeIsolated {
                let manager = Unmanaged<TilingShortcutManager>.fromOpaque(context).takeUnretainedValue()
                guard identifier.signature == manager.signature, let command = manager.commands[identifier.id] else { return OSStatus(eventNotHandledErr) }
                if GetEventKind(event) == UInt32(kEventHotKeyReleased) {
                    manager.pressed.remove(identifier.id)
                } else if manager.pressed.insert(identifier.id).inserted {
                    manager.onCommand?(command)
                }
                return noErr
            }
        }, eventTypes.count, &eventTypes, Unmanaged.passUnretained(self).toOpaque(), &handler)
        guard result == noErr else { self.onCommand = nil; return ["macOS couldn’t start window shortcuts. Pause tools and start them again."] }
        var problems: [String] = []
        var seen: Set<TilingShortcut> = []
        let systemShortcuts = enabledSystemShortcuts()
        for (index, binding) in bindings.enumerated() {
            guard let shortcut = binding.shortcut else { continue }
            guard shortcut.isValid, seen.insert(shortcut).inserted,
                  !TilingShortcutPreferences.conflictsWithScreenshot(shortcut, bindings: screenshotBindings) else {
                problems.append("\(binding.command.title): choose a different shortcut.")
                continue
            }
            guard !systemShortcuts.contains(shortcut) else {
                problems.append("\(shortcut.title) is reserved in macOS Keyboard Shortcuts and was left available to macOS.")
                continue
            }
            let identifier = UInt32(index + 1)
            var registration: EventHotKeyRef?
            let status = RegisterEventHotKey(shortcut.keyCode, shortcut.modifiers,
                                            EventHotKeyID(signature: signature, id: identifier),
                                            GetApplicationEventTarget(), 0, &registration)
            if status == noErr, let registration {
                registrations.append(registration)
                commands[identifier] = binding.command
            } else {
                problems.append("\(shortcut.title) is unavailable for \(binding.command.title.lowercased()). Change its keys or free them in the other app.")
            }
        }
        currentBindings = bindings
        currentScreenshotBindings = screenshotBindings
        currentProblems = problems
        return problems
    }

    private func enabledSystemShortcuts() -> Set<TilingShortcut> {
        var entries: Unmanaged<CFArray>?
        guard CopySymbolicHotKeys(&entries) == noErr,
              let values = entries?.takeRetainedValue() as? [[String: Any]] else { return [] }
        return Set(values.compactMap { entry in
            guard (entry[kHISymbolicHotKeyEnabled as String] as? Bool) == true,
                  let code = entry[kHISymbolicHotKeyCode as String] as? NSNumber,
                  let modifiers = entry[kHISymbolicHotKeyModifiers as String] as? NSNumber else { return nil }
            return TilingShortcut(keyCode: code.uint32Value, modifiers: modifiers.uint32Value & TilingShortcut.supportedModifiers)
        })
    }

    func stop() {
        for registration in registrations { UnregisterEventHotKey(registration) }
        registrations.removeAll()
        if let handler { RemoveEventHandler(handler) }
        handler = nil
        commands.removeAll()
        pressed.removeAll()
        onCommand = nil
        currentBindings.removeAll()
        currentScreenshotBindings.removeAll()
        currentProblems.removeAll()
    }
}
