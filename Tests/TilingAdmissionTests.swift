import Testing
import Foundation
#if SWIFT_PACKAGE
@testable import DeskWispCore
#endif

private func admissionCandidate(_ id: UInt32 = 10, pid: Int32 = 100,
                                path: String = "/Applications/Browser.app", launch: TimeInterval? = 1000) -> TilingAdmission.Candidate {
    .init(reference: .init(id: id, pid: pid), path: path, launchDate: launch.map { Date(timeIntervalSinceReferenceDate: $0) })
}

@Test func newWindowPolicyDefaultsToExistingBehaviorAndRoundTripsFloat() throws {
    for json in ["{}", #"{"newWindows":"futureMode"}"#, #"{"newWindows":true}"#] {
        #expect(try JSONDecoder().decode(TilingPreferences.self, from: Data(json.utf8)).newWindows == .joinTiling)
    }
    var preferences = TilingPreferences()
    preferences.newWindows = .float
    #expect(try JSONDecoder().decode(TilingPreferences.self, from: JSONEncoder().encode(preferences)) == preferences)
}

@Test func exactAdmissionNeverTransfersToAnExtraOrReplacementWindow() {
    let original = admissionCandidate()
    var ledger = TilingAdmission(sessionToken: "login-A")
    ledger.accept(original)
    #expect(ledger.contains(original))
    #expect(!ledger.contains(admissionCandidate(11))) // Extra window, same app.
    #expect(!ledger.contains(admissionCandidate(pid: 101)))
    #expect(!ledger.contains(admissionCandidate(path: "/Applications/Other.app")))
    #expect(!ledger.contains(admissionCandidate(launch: 2000))) // Reused PID.
    #expect(!ledger.contains(admissionCandidate(launch: nil)))
    ledger.remove(original.reference)
    #expect(!ledger.contains(original))
}

@Test func sameOpenWindowsSurviveDeskWispRestartWithoutAdmittingLaterWindows() {
    let name = "DeskWispAdmissionTests.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: name)!
    defer { defaults.removePersistentDomain(forName: name) }
    let firstDesktop = admissionCandidate(), otherDesktop = admissionCandidate(20)
    var ledger = TilingAdmission(sessionToken: "boot-A/login-A")
    ledger.accept(firstDesktop); ledger.accept(otherDesktop)
    ledger.save(to: defaults)
    let restarted = TilingAdmission.load(from: defaults, sessionToken: "boot-A/login-A")
    #expect(restarted.contains(firstDesktop))
    #expect(restarted.contains(otherDesktop)) // Not pruned by the visible desk.
    #expect(!restarted.contains(admissionCandidate(21)))
    #expect(!restarted.contains(admissionCandidate(20, launch: 2000)))
    #expect(!TilingAdmission.load(from: defaults, sessionToken: "boot-A/login-B").contains(firstDesktop))
    #expect(!TilingAdmission.load(from: defaults, sessionToken: "boot-B/login-A").contains(firstDesktop))
    #expect(!TilingAdmission.load(from: defaults, sessionToken: nil).contains(firstDesktop))
}

@Test func missingProcessOrSessionIdentityAllowsOnlyExplicitRuntimeAdmission() {
    let name = "DeskWispAdmissionTests.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: name)!
    defer { defaults.removePersistentDomain(forName: name) }
    let noLaunchDate = admissionCandidate(launch: nil)
    var ledger = TilingAdmission(sessionToken: "login-A")
    ledger.accept(noLaunchDate)
    #expect(ledger.contains(noLaunchDate))
    ledger.save(to: defaults)
    #expect(!TilingAdmission.load(from: defaults, sessionToken: "login-A").contains(noLaunchDate))
    let original = admissionCandidate()
    var unknownSession = TilingAdmission(sessionToken: nil)
    unknownSession.accept(original)
    #expect(unknownSession.contains(original))
    unknownSession.save(to: defaults)
    #expect(!TilingAdmission.load(from: defaults, sessionToken: nil).contains(original))
}

@Test func terminatingAnAppRemovesOnlyItsOwnAdmissionAndCorruptionDoesNotAdmit() throws {
    let first = admissionCandidate(), other = admissionCandidate(20, pid: 200)
    var ledger = TilingAdmission(sessionToken: "login-A")
    ledger.accept(first); ledger.accept(other)
    ledger.remove(processID: first.reference.pid)
    #expect(!ledger.contains(first) && ledger.contains(other))
    ledger.accept(admissionCandidate(0))
    ledger.accept(admissionCandidate(30, pid: 0))
    ledger.accept(admissionCandidate(40, path: "relative.app"))
    #expect(!ledger.contains(admissionCandidate(0)))
    #expect(!ledger.contains(admissionCandidate(30, pid: 0)))
    #expect(!ledger.contains(admissionCandidate(40, path: "relative.app")))
    let name = "DeskWispAdmissionTests.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: name)!
    defer { defaults.removePersistentDomain(forName: name) }
    defaults.set(Data("corrupt".utf8), forKey: TilingAdmission.key)
    #expect(!TilingAdmission.load(from: defaults, sessionToken: "login-A").contains(first))
    defaults.set(Data(#"{"version":2,"sessionToken":"login-A","windows":[]}"#.utf8), forKey: TilingAdmission.key)
    #expect(!TilingAdmission.load(from: defaults, sessionToken: "login-A").contains(first))
}
