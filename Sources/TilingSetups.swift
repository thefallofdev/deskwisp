import Foundation

enum TilingDesktopIdentity {
    // WindowServer gives the original native desktop a present but empty
    // UUID. Preserve that semantic identity explicitly, scoped to its display;
    // never substitute an ordinal or a transient numeric Space ID.
    static let nativeDefault = "native-default"
    static func isValidSaved(_ value: String) -> Bool { value == nativeDefault || UUID(uuidString: value) != nil }
}

struct TilingSetupDisplay: Codable, Equatable, Identifiable {
    var id: String
    var name: String
    var settings: TilingScreenSettings
    // Only application paths and tile membership are saved, never document
    // names, window titles, contents, screenshots, or ephemeral window IDs.
    var tiles: [[String]]
    // nil is a legacy snapshot of the visible desktop. Its desktop identity
    // must never be guessed during migration.
    var desktops: [TilingSetupDesktop]? = nil

    var allAppPaths: Set<String> {
        Set(desktops?.filter(\.verifiedVisibleCapture).flatMap { $0.tiles.flatMap { $0 } } ?? tiles.flatMap { $0 })
    }
    var windowCount: Int { desktops.map { $0.reduce(0) { $0 + $1.windowCount } } ?? tiles.flatMap { $0 }.count }
    var verifiedDesktopCount: Int { desktops?.filter(\.verifiedVisibleCapture).count ?? 0 }
    var unverifiedDesktopCount: Int { desktops?.filter { !$0.verifiedVisibleCapture }.count ?? 0 }
    var needsDesktopVerification: Bool { desktops == nil || unverifiedDesktopCount > 0 }

    func merging(desktops captured: [TilingSetupDesktop]) -> Self {
        var result = self
        var sections = Dictionary(uniqueKeysWithValues: (desktops ?? []).map { ($0.id, $0) })
        for desktop in captured { sections[desktop.id] = desktop }
        result.desktops = sections.values.sorted { ($0.ordinal, $0.id) < ($1.ordinal, $1.id) }
        return result
    }
}

struct TilingSetupDesktop: Codable, Equatable, Identifiable {
    var id: String // Space UUID or the explicit native-default identity.
    var ordinal: Int
    var settings: TilingScreenSettings
    var tiles: [[String]]
    var normalizedFrames: [TilingSetupFrame]? = nil
    // An AX application window list covers only currently visible desktops.
    // Older snapshots never recorded this evidence, so missing flags are false.
    var verifiedVisibleCapture = false
    var windowCount: Int { verifiedVisibleCapture ? tiles.reduce(0) { $0 + $1.count } : 0 }
}

extension TilingSetupDesktop {
    private enum CodingKeys: String, CodingKey { case id, ordinal, settings, tiles, normalizedFrames, verifiedVisibleCapture }
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(String.self, forKey: .id)
        ordinal = try values.decode(Int.self, forKey: .ordinal)
        settings = try values.decode(TilingScreenSettings.self, forKey: .settings)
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

    var isValid: Bool {
        [x, y, width, height].allSatisfy(\.isFinite) && x >= 0 && y >= 0 && width > 0 && height > 0 &&
            x + width <= 1.000001 && y + height <= 1.000001
    }
    init?(frame: CGRect, in area: CGRect) {
        guard area.width > 0, area.height > 0,
              [area.minX, area.minY, area.width, area.height, frame.minX, frame.minY, frame.width, frame.height].allSatisfy(\.isFinite) else { return nil }
        x = Double((frame.minX - area.minX) / area.width)
        y = Double((frame.minY - area.minY) / area.height)
        width = Double(frame.width / area.width)
        height = Double(frame.height / area.height)
        guard isValid else { return nil }
    }
    func frame(in area: CGRect) -> CGRect? {
        guard isValid, area.width > 0, area.height > 0,
              [area.minX, area.minY, area.width, area.height].allSatisfy(\.isFinite) else { return nil }
        return CGRect(x: area.minX + area.width * x, y: area.minY + area.height * y,
                      width: area.width * width, height: area.height * height)
    }
}

struct TilingSetup: Codable, Equatable, Identifiable {
    var id = UUID()
    var name: String
    var displays: [TilingSetupDisplay]
    var allAppPaths: Set<String> { displays.reduce(into: Set<String>()) { $0.formUnion($1.allAppPaths) } }
    var appCount: Int { allAppPaths.count }
    var desktopCount: Int { verifiedDesktopCount }
    var verifiedDesktopCount: Int { displays.reduce(0) { $0 + $1.verifiedDesktopCount } }
    var unverifiedDesktopCount: Int { displays.reduce(0) { $0 + $1.unverifiedDesktopCount } }
    var needsDesktopVerification: Bool { displays.contains(where: \.needsDesktopVerification) }
    var windowCount: Int { displays.reduce(0) { $0 + $1.windowCount } }
    static let key = "TilingSetups.v1"
    static func load(from defaults: UserDefaults = .standard) -> [Self] {
        guard let data = defaults.data(forKey: key), let saved = try? JSONDecoder().decode([Self].self, from: data) else { return [] }
        var ids = Set<UUID>()
        return saved.filter { setup in
            ids.insert(setup.id).inserted && !setup.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            !setup.displays.isEmpty && setup.displays.count <= 16 &&
            Set(setup.displays.map(\.id)).count == setup.displays.count &&
            setup.displays.allSatisfy(\.isValid)
        }
    }
}

private extension TilingSetupDisplay {
    var isValid: Bool {
        guard !id.isEmpty, Self.validTiles(tiles, limit: 5) else { return false }
        guard let desktops else { return true }
        return !desktops.isEmpty && desktops.count <= 64 && Set(desktops.map(\.id)).count == desktops.count &&
            desktops.allSatisfy { desktop in
                guard TilingDesktopIdentity.isValidSaved(desktop.id), desktop.ordinal > 0,
                      Self.validTiles(desktop.tiles, limit: desktop.normalizedFrames == nil ? 5 : 64) else { return false }
                return desktop.normalizedFrames.map { $0.count == desktop.tiles.count && $0.allSatisfy(\.isValid) } ?? true
            }
    }
    static func validTiles(_ tiles: [[String]], limit: Int) -> Bool {
        tiles.count <= limit && tiles.allSatisfy { !$0.isEmpty && $0.count <= 64 && $0.allSatisfy { $0.hasPrefix("/") && $0.hasSuffix(".app") } }
    }
}
