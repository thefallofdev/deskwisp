import Foundation

/// Everything a person sets, in one readable file. Window identities, learned
/// sizes and permissions belong to one Mac and stay out of it.
struct SettingsFile: Codable, Equatable {
    static let currentVersion = 1
    var deskwispSettings = currentVersion
    var mouse: Preferences
    var tiling: TilingPreferences
    var shortcuts: TilingShortcutPreferences
    var setups: [TilingSetup]

    enum Problem: LocalizedError {
        case unreadable, newer
        var errorDescription: String? {
            switch self {
            case .unreadable: "That isn’t a DeskWisp settings file. Nothing changed."
            case .newer: "That file is from a newer DeskWisp. Update first; nothing changed."
            }
        }
    }

    func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(self)
    }
    static func read(_ data: Data) throws -> Self {
        struct Version: Decodable { let deskwispSettings: Int }
        guard let version = try? JSONDecoder().decode(Version.self, from: data) else { throw Problem.unreadable }
        guard version.deskwispSettings <= currentVersion else { throw Problem.newer }
        guard var file = try? JSONDecoder().decode(Self.self, from: data) else { throw Problem.unreadable }
        file.mouse = file.mouse.validated
        file.tiling = file.tiling.validated
        file.shortcuts = file.shortcuts.sanitized
        return file
    }
    /// Imported setups replace the ones they share an identity with. Others stay.
    func merging(into existing: [TilingSetup]) -> [TilingSetup] {
        let imported = Set(setups.map(\.id))
        return existing.filter { !imported.contains($0.id) } + setups
    }
}
