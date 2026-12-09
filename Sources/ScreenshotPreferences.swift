import Cocoa

enum ScreenshotKind: String, Codable, CaseIterable, Identifiable {
    case region, screen
    var id: String { rawValue }
    var title: String { self == .region ? "Region & window" : "Full screen" }
    var outputs: [ScreenshotOutput] { self == .region ? [.clipboard, .file, .clipboardAndFile] : [.clipboard, .file] }
    func symbolicID(for output: ScreenshotOutput) -> UInt32 {
        switch (self, output) {
        case (.screen, .file), (.screen, .clipboardAndFile): 28
        case (.screen, .clipboard): 29
        case (.region, .file), (.region, .clipboardAndFile): 30
        case (.region, .clipboard): 31
        }
    }
}

enum ScreenshotOutput: String, Codable, CaseIterable, Identifiable {
    case clipboard, file, clipboardAndFile
    var id: String { rawValue }
    var title: String {
        switch self {
        case .clipboard: "Clipboard only"
        case .file: "File + thumbnail"
        case .clipboardAndFile: "Clipboard + file + thumbnail"
        }
    }
}

enum ScreenshotModifiers: String, Codable, CaseIterable, Identifiable {
    case commandShift, commandOption, controlOption
    var id: String { rawValue }
    var title: String { switch self { case .commandShift: "⇧⌘"; case .commandOption: "⌥⌘"; case .controlOption: "⌃⌥" } }
    var flags: CGEventFlags {
        switch self {
        case .commandShift: [.maskCommand, .maskShift]
        case .commandOption: [.maskCommand, .maskAlternate]
        case .controlOption: [.maskControl, .maskAlternate]
        }
    }
}

struct ScreenshotShortcut: Codable, Equatable {
    var modifiers: ScreenshotModifiers = .commandShift
    var digit: Int
    static let codes: [Int64] = [29, 18, 19, 20, 21, 23, 22, 26, 28, 25]
    var code: Int64? { Self.codes.indices.contains(digit) ? Self.codes[digit] : nil }
    var title: String { modifiers.title + String(digit) }
    var isValid: Bool { code != nil && !(modifiers == .commandShift && digit == 5) }
    func matches(code: Int64, flags: CGEventFlags) -> Bool {
        isValid && self.code == code && flags.intersection([.maskCommand, .maskShift, .maskControl, .maskAlternate]) == modifiers.flags
    }
}

struct ScreenshotBinding: Codable, Equatable, Identifiable {
    var kind: ScreenshotKind
    var shortcut: ScreenshotShortcut
    var output: ScreenshotOutput
    var id: ScreenshotKind { kind }
    static let defaults: [Self] = [
        .init(kind: .region, shortcut: .init(digit: 4), output: .clipboard),
        .init(kind: .screen, shortcut: .init(digit: 3), output: .file)
    ]
}

struct ScreenshotPreferences: Codable, Equatable {
    var enabled = false
    var bindings = ScreenshotBinding.defaults
    static let key = "Screenshots.v1"
    var problem: String? {
        guard bindings.count == 2, Set(bindings.map(\.kind)) == Set(ScreenshotKind.allCases) else { return "Choose one shortcut for each capture type." }
        guard bindings.allSatisfy({ $0.kind.outputs.contains($0.output) }) else { return "Choose a supported destination for each capture type." }
        guard bindings.allSatisfy({ $0.shortcut.isValid }) else { return "⌘⇧5 stays available for the macOS screenshot and recording toolbar. Choose another shortcut." }
        guard bindings[0].shortcut != bindings[1].shortcut else { return "Each capture type needs a different shortcut." }
        return nil
    }
    func binding(code: Int64, flags: CGEventFlags) -> ScreenshotBinding? {
        guard enabled, problem == nil else { return nil }
        return bindings.first { $0.shortcut.matches(code: code, flags: flags) }
    }
    static func load(from defaults: UserDefaults = .standard) -> Self {
        guard let data = defaults.data(forKey: key), let saved = try? JSONDecoder().decode(Self.self, from: data), saved.problem == nil else { return Self() }
        return saved
    }
}

// Only screenshot destination and thumbnail preferences are changed. A nil value means the key was
// absent; restoring it removes our override instead of inventing a default.
struct ScreenshotSystemSnapshot: Codable, Equatable {
    var target: String?
    var thumbnail: Bool?
    var screenshotTarget: String? = nil
    var version: Int? = 2
    static let key = "ScreenshotSystemSnapshot.v1"
    var filePreviewsReady: Bool { (screenshotTarget ?? target ?? "file") == "file" && (thumbnail ?? true) }
    func upgradingLegacyBackup(currentScreenshotTarget: String?) -> Self {
        guard version == nil else { return self }
        var updated = self
        // The first build never wrote the separate screenshot destination, so
        // preserve its current value before the corrected build first changes it.
        updated.screenshotTarget = currentScreenshotTarget
        updated.version = 2
        return updated
    }
}
