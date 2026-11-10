import Testing
import Cocoa
#if SWIFT_PACKAGE
@testable import DeskWispCore
#endif

private func workflowWindow(_ id: UInt32, path: String = "/Applications/Browser.app") -> TilingAdmission.Candidate {
    .init(reference: .init(id: id, pid: 100), path: path,
          launchDate: Date(timeIntervalSinceReferenceDate: 1000))
}

private func admittedSnapshot(_ windows: [TilingAdmission.Candidate], ledger: TilingAdmission,
                              policy: TilingNewWindows = .float, floated: Set<WindowReference> = [],
                              excluded: Set<String> = []) -> TilingMembershipSnapshot {
    TilingMembershipSnapshot(windows: Dictionary(uniqueKeysWithValues: windows.filter {
        ledger.permits($0, policy: policy, explicitlyFloating: floated.contains($0.reference), appExcluded: excluded.contains($0.path))
    }.map { ($0.reference, "display-A") }),
    workAreas: ["display-A": CGRect(x: 0, y: 0, width: 1920, height: 1080)])
}

@Test func troubleshootingAndExtraBrowserWindowsDoNotDisturbAnEstablishedDesk() {
    let browser = workflowWindow(1), notes = workflowWindow(2, path: "/System/Applications/Notes.app")
    let safari = workflowWindow(3, path: "/Applications/Safari.app"), extraBrowser = workflowWindow(4)
    var ledger = TilingAdmission(sessionToken: "same-login")
    ledger.accept(browser); ledger.accept(notes)
    var assignment = TilingAssignment(stacks: [[browser.reference], [notes.reference]])
    let original = assignment
    var membership = TilingMembershipTracker()
    membership.commit(admittedSnapshot([browser, notes], ledger: ledger), displays: ["display-A"])
    let withOneOffs = admittedSnapshot([browser, notes, safari, extraBrowser], ledger: ledger)
    #expect(!membership.needsReflow(withOneOffs))
    // Even a forced spacing/display pass has no authority over the one-offs.
    assignment.reconcile([browser, notes, safari, extraBrowser].filter {
        ledger.permits($0, policy: .float, explicitlyFloating: false, appExcluded: false)
    }.map(\.reference), capacity: 2, active: extraBrowser.reference, stackOverflow: true)
    #expect(assignment.stacks == original.stacks)
    #expect(!assignment.windows.contains(safari.reference))
    #expect(!assignment.windows.contains(extraBrowser.reference))
    // Opening then closing only the troubleshooting windows is a no-change read.
    #expect(!membership.needsReflow(admittedSnapshot([browser, notes], ledger: ledger)))
}

@Test func explicitAddAdmitsOnlyTheChosenWindowWhileCloseStillReflowsTheDesk() {
    let browser = workflowWindow(1), notes = workflowWindow(2, path: "/System/Applications/Notes.app")
    let chosen = workflowWindow(3), other = workflowWindow(4)
    var ledger = TilingAdmission(sessionToken: "same-login")
    ledger.accept(browser); ledger.accept(notes)
    var membership = TilingMembershipTracker()
    membership.commit(admittedSnapshot([browser, notes], ledger: ledger), displays: ["display-A"])
    ledger.accept(chosen)
    let added = admittedSnapshot([browser, notes, chosen, other], ledger: ledger)
    #expect(membership.needsReflow(added))
    #expect(Set(added.windows.keys) == [browser.reference, notes.reference, chosen.reference])
    membership.commit(added, displays: ["display-A"])
    let closed = admittedSnapshot([browser, chosen, other], ledger: ledger)
    #expect(membership.needsReflow(closed))
    var assignment = TilingAssignment(stacks: [[browser.reference], [notes.reference, chosen.reference]])
    assignment.reconcile([browser.reference, chosen.reference], capacity: 2, active: browser.reference, stackOverflow: true)
    #expect(assignment.stacks == [[browser.reference], [chosen.reference]])
    #expect(!assignment.windows.contains(other.reference))
}

@Test func floatAndAppExclusionsOverrideAdmissionInBothPolicies() {
    let browser = workflowWindow(1), notes = workflowWindow(2, path: "/System/Applications/Notes.app")
    var ledger = TilingAdmission(sessionToken: "same-login")
    ledger.accept(browser); ledger.accept(notes)
    for policy in TilingNewWindows.allCases {
        let snapshot = admittedSnapshot([browser, notes], ledger: ledger, policy: policy,
                                        floated: [browser.reference], excluded: [notes.path])
        #expect(snapshot.windows.isEmpty)
        #expect(!ledger.permits(nil, policy: policy, explicitlyFloating: true, appExcluded: false))
        #expect(!ledger.permits(nil, policy: policy, explicitlyFloating: false, appExcluded: true))
    }
    #expect(ledger.permits(nil, policy: .joinTiling, explicitlyFloating: false, appExcluded: false))
    #expect(!ledger.permits(nil, policy: .float, explicitlyFloating: false, appExcluded: false))
}

@Test func restartedManagedGridPreservesTileIdentityAfterMinimumSizeRefit() throws {
    let area = CGRect(x: 0, y: 0, width: 1600, height: 1000)
    var settings = TilingScreenSettings(); settings.capacity = 4
    let frames = try #require(TilingGeometry.fittedFrames(in: area, settings: settings, minimums: [
        CGSize(width: 900, height: 100), CGSize(width: 200, height: 100),
        CGSize(width: 200, height: 100), CGSize(width: 200, height: 100)
    ]))
    let windows = (1...4).map { workflowWindow(UInt32($0)) }
    var ledger = TilingAdmission(sessionToken: "same-login")
    for window in windows { ledger.accept(window) }
    let candidates = zip(windows, frames).filter {
        ledger.permits($0.0, policy: .float, explicitlyFloating: false, appExcluded: false)
    }.map { window, frame in
        TilingWorkspaceGrouping.Candidate(reference: window.reference, path: window.path, frame: frame)
    }
    let grouped = try #require(TilingWorkspaceGrouping.group(candidates, in: area, settings: settings))
    #expect(grouped.flatMap(\.references) == windows.map(\.reference))
}
