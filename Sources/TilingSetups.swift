import Foundation

enum TilingDesktopIdentity {
    // WindowServer gives the original native desktop a present but empty
    // UUID. Preserve that semantic identity explicitly, scoped to its display;
    // never substitute an ordinal or a transient numeric Space ID.
    static let nativeDefault = "native-default"
    static func isValidSaved(_ value: String) -> Bool { value == nativeDefault || UUID(uuidString: value) != nil }
}

// Setups were captured by hand up to 0.10. These types only read them, so that
// they can become desks. Nothing writes them any more.
struct TilingSetup: Codable, Equatable {
    var name: String
    var displays: [TilingSetupDisplay]
    static let key = "TilingSetups.v1"
    static func load(from defaults: UserDefaults) -> [Self] {
        guard let data = defaults.data(forKey: key) else { return [] }
        return (try? JSONDecoder().decode([Self].self, from: data)) ?? []
    }
}

struct TilingSetupDisplay: Codable, Equatable {
    var id: String
    var name: String
    // nil is a snapshot from before desktops were identified. It cannot be used.
    var desktops: [TilingSetupDesktop]?
}

struct TilingSetupDesktop: Codable, Equatable {
    var id: String
    var ordinal: Int
    var tiles: [[String]]
    var normalizedFrames: [TilingSetupFrame]?
    var verifiedVisibleCapture = false
}

extension TilingSetupDesktop {
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(String.self, forKey: .id)
        ordinal = try values.decode(Int.self, forKey: .ordinal)
        tiles = try values.decode([[String]].self, forKey: .tiles)
        normalizedFrames = try values.decodeIfPresent([TilingSetupFrame].self, forKey: .normalizedFrames)
        verifiedVisibleCapture = (try? values.decode(Bool.self, forKey: .verifiedVisibleCapture)) ?? false
    }
}

struct TilingSetupFrame: Codable, Equatable {
    var x: Double
    var y: Double
    var width: Double
    var height: Double
}
