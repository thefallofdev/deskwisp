import Foundation

// A guided capture is a draft value. Nothing here writes preferences, admits
// windows to automatic tiling, or changes the user's current desktop.
struct TilingSetupCaptureSession {
    enum Failure: Error, Equatable {
        case topologyChanged, noVisibleDesktop, unverifiedDesktop, inconsistentWindows, unknownWindow

        var message: String {
            switch self {
            case .topologyChanged: "The connected displays or desktops changed. Restart this capture."
            case .noVisibleDesktop: "Visit a normal desktop, then capture the visible desktops."
            case .unverifiedDesktop: "Only the currently visible desktops can be verified. Visit the desktop and capture it again."
            case .inconsistentWindows: "The captured windows could not be matched to their tiles. Capture the desktop again."
            case .unknownWindow: "A window changed after capture began. Leave new windows floating and capture the desktop again."
            }
        }
    }

    private let originalCatalog: TilingDesktopCatalog
    private let baseline: [WindowReference: TilingAdmission.Candidate]
    private let requiredLocations: Set<TilingDesktopLocation>
    private(set) var draft: TilingSetup
    private(set) var references: [TilingDesktopLocation: [WindowReference]] = [:]
    private(set) var coveredLocations: Set<TilingDesktopLocation> = []

    var covered: Int { coveredLocations.count }
    var total: Int { requiredLocations.count }
    var isComplete: Bool { total > 0 && coveredLocations == requiredLocations }
    var selectedCandidates: [TilingAdmission.Candidate] {
        Set(references.values.flatMap { $0 }).sorted { ($0.pid, $0.id) < ($1.pid, $1.id) }.compactMap { baseline[$0] }
    }

    init(setup: TilingSetup, catalog: TilingDesktopCatalog, baseline: [TilingAdmission.Candidate]) {
        draft = setup
        originalCatalog = catalog
        requiredLocations = Set(catalog.desktops.map(\.location))
        // Conflicting snapshots of one runtime identity do not authorize either
        // version. A new window from the same app never inherits permission.
        self.baseline = Dictionary(grouping: baseline, by: \.reference).compactMapValues { candidates in
            guard let first = candidates.first,
                  first.reference.id != 0, first.reference.pid > 0,
                  first.path.hasPrefix("/"), first.path.hasSuffix(".app"), !first.path.contains("\0"),
                  first.launchDate.map({ $0.timeIntervalSinceReferenceDate.isFinite }) != false,
                  candidates.allSatisfy({ $0 == first }) else { return nil }
            return first
        }
    }

    func permitsCandidate(_ candidate: TilingAdmission.Candidate) -> Bool {
        baseline[candidate.reference] == candidate
    }

    func matchesTopology(_ catalog: TilingDesktopCatalog) -> Bool {
        originalCatalog.hasSameTopology(as: catalog)
    }

    // The caller supplies only sections read from the current desktops. Empty
    // desktops need an explicit empty section and references entry too, so an
    // unread desktop cannot look like a verified empty one.
    mutating func stage(displays: [TilingSetupDisplay],
                        references capturedReferences: [TilingDesktopLocation: [WindowReference]],
                        catalog: TilingDesktopCatalog) throws {
        guard matchesTopology(catalog) else { throw Failure.topologyChanged }
        guard !displays.isEmpty, displays.count == Set(displays.map(\.id)).count else { throw Failure.noVisibleDesktop }
        let current = Set(catalog.desktops.filter(\.isCurrent).map(\.location))
        var stagedLocations = Set<TilingDesktopLocation>()
        for display in displays {
            guard let sections = display.desktops, !sections.isEmpty,
                  sections.count == Set(sections.map(\.id)).count else { throw Failure.noVisibleDesktop }
            for desktop in sections {
                let location = TilingDesktopLocation(displayID: display.id, desktopID: desktop.id)
                guard requiredLocations.contains(location), current.contains(location), desktop.verifiedVisibleCapture else {
                    throw Failure.unverifiedDesktop
                }
                guard let live = catalog.desktops.first(where: { $0.location == location }),
                      live.ordinal == desktop.ordinal,
                      let windows = capturedReferences[location], windows.count == desktop.windowCount,
                      Set(windows).count == windows.count, desktop.tiles.count <= 5,
                      desktop.tiles.allSatisfy({ !$0.isEmpty && $0.count <= 64 }),
                      desktop.normalizedFrames.map({ $0.count == desktop.tiles.count && $0.allSatisfy(\.isValid) }) != false else {
                    throw Failure.inconsistentWindows
                }
                for (reference, path) in zip(windows, desktop.tiles.flatMap({ $0 })) {
                    guard let original = baseline[reference], original.path == path else { throw Failure.unknownWindow }
                }
                stagedLocations.insert(location)
            }
        }
        guard Set(capturedReferences.keys) == stagedLocations else { throw Failure.inconsistentWindows }

        var next = draft
        for display in displays {
            if let index = next.displays.firstIndex(where: { $0.id == display.id }) {
                next.displays[index] = next.displays[index].merging(desktops: display.desktops ?? [])
                next.displays[index].name = display.name
            } else { next.displays.append(display) }
        }
        draft = next
        references.merge(capturedReferences) { _, fresh in fresh }
        coveredLocations.formUnion(stagedLocations)
    }
}
