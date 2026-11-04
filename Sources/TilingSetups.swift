import Foundation

struct TilingSetupDisplay: Codable, Equatable, Identifiable {
    var id: String
    var name: String
    var settings: TilingScreenSettings
    // Only application paths and tile membership are saved, never document
    // names, window titles, contents, screenshots, or ephemeral window IDs.
    var tiles: [[String]]
}

struct TilingSetup: Codable, Equatable, Identifiable {
    var id = UUID()
    var name: String
    var displays: [TilingSetupDisplay]
    var appCount: Int { Set(displays.flatMap { $0.tiles.flatMap { $0 } }).count }
    static let key = "TilingSetups.v1"
    static func load(from defaults: UserDefaults = .standard) -> [Self] {
        guard let data = defaults.data(forKey: key), let saved = try? JSONDecoder().decode([Self].self, from: data) else { return [] }
        var ids = Set<UUID>()
        return saved.filter { setup in
            ids.insert(setup.id).inserted && !setup.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            !setup.displays.isEmpty && setup.displays.count <= 16 &&
            Set(setup.displays.map(\.id)).count == setup.displays.count &&
            setup.displays.allSatisfy { display in
                !display.id.isEmpty && display.tiles.count <= 5 &&
                display.tiles.allSatisfy { !$0.isEmpty && $0.count <= 64 && $0.allSatisfy { $0.hasPrefix("/") && $0.hasSuffix(".app") } }
            }
        }
    }
}
