import Cocoa
import Security
import Darwin

// This ledger remembers explicitly managed windows across a DeskWisp restart,
// not a restart of their owning apps or login session. Reusable Setups continue
// to contain app paths and tile membership without these transient identities.
struct TilingAdmission {
    struct Candidate: Equatable {
        let reference: WindowReference
        let path: String
        let launchDate: Date?
    }

    private struct Entry: Codable, Equatable {
        let windowID: UInt32
        let processID: Int32
        let path: String
        let launchDate: Date?

        init(_ candidate: Candidate) {
            windowID = candidate.reference.id
            processID = candidate.reference.pid
            path = candidate.path
            launchDate = candidate.launchDate
        }
        var reference: WindowReference { .init(id: windowID, pid: processID) }
        var valid: Bool {
            windowID != 0 && processID > 0 && path.hasPrefix("/") && path.hasSuffix(".app") &&
            !path.contains("\0") && (launchDate.map { $0.timeIntervalSinceReferenceDate.isFinite } ?? true)
        }
    }

    private struct Saved: Codable {
        let version: Int
        let sessionToken: String
        let windows: [Entry]
    }

    static let key = "TilingAdmission.v1"
    private let sessionToken: String?
    private var entries: [Entry] = []

    init(sessionToken: String?) {
        self.sessionToken = sessionToken.flatMap { $0.isEmpty ? nil : $0 }
    }

    func contains(_ candidate: Candidate) -> Bool {
        let entry = Entry(candidate)
        return entry.valid && entries.contains(entry)
    }

    func permits(_ candidate: Candidate?, policy: TilingNewWindows,
                 explicitlyFloating: Bool, appExcluded: Bool) -> Bool {
        guard !explicitlyFloating, !appExcluded else { return false }
        return policy == .joinTiling || candidate.map { contains($0) } == true
    }

    // An exact new identity replaces only a stale record for the same CG ID and
    // PID. Other windows from the same application never inherit admission.
    mutating func accept(_ candidate: Candidate) {
        let entry = Entry(candidate)
        guard entry.valid else { return }
        remove(candidate.reference)
        entries.append(entry)
    }

    mutating func remove(_ reference: WindowReference) {
        entries.removeAll { $0.reference == reference }
    }

    mutating func remove(processID: Int32) {
        entries.removeAll { $0.processID == processID }
    }

    func save(to defaults: UserDefaults = .standard) {
        guard let sessionToken else { return }
        // Some apps have no LaunchServices launch date. Their explicit Add
        // works for this controller's lifetime, but cannot authorize a restart.
        let saved = Saved(version: 1, sessionToken: sessionToken,
                          windows: entries.filter { $0.valid && $0.launchDate != nil })
        guard let data = try? JSONEncoder().encode(saved) else { return }
        defaults.set(data, forKey: Self.key)
    }

    static func load(from defaults: UserDefaults = .standard, sessionToken: String?) -> Self {
        var ledger = Self(sessionToken: sessionToken)
        guard let sessionToken = ledger.sessionToken,
              let data = defaults.data(forKey: key), data.count <= 2_000_000,
              let saved = try? JSONDecoder().decode(Saved.self, from: data),
              saved.version == 1, saved.sessionToken == sessionToken,
              saved.windows.count <= 4096 else { return ledger }
        var seen = Set<WindowReference>()
        ledger.entries = saved.windows.filter {
            $0.valid && $0.launchDate != nil && seen.insert($0.reference).inserted
        }
        return ledger
    }
}

// Platform reads are kept out of the value model. A PID alone is not a process
// identity: it must still name the expected app and have the same launch date.
enum TilingAdmissionEnvironment {
    static func candidate(reference: WindowReference, path: String) -> TilingAdmission.Candidate? {
        guard let app = NSRunningApplication(processIdentifier: reference.pid),
              !app.isTerminated, app.bundleURL?.path == path else { return nil }
        return .init(reference: reference, path: path, launchDate: app.launchDate)
    }

    static func sessionToken() -> String? {
        var count = 0
        guard sysctlbyname("kern.bootsessionuuid", nil, &count, nil, 0) == 0,
              count > 1, count <= 128 else { return nil }
        var bytes = [CChar](repeating: 0, count: count)
        guard sysctlbyname("kern.bootsessionuuid", &bytes, &count, nil, 0) == 0,
              let bootID = UUID(uuidString: String(cString: bytes)) else { return nil }
        var sessionID: SecuritySessionId = 0
        guard SessionGetInfo(callerSecuritySession, &sessionID, nil) == errSecSuccess,
              sessionID != noSecuritySession else { return nil }
        return "\(bootID.uuidString)/\(getuid())/\(sessionID)"
    }
}
