import Testing
import Foundation
#if SWIFT_PACKAGE
@testable import DeskWispCore
#endif

private let one = "native-default", two = "E73E0637-205C-4DC5-9D42-75AA940D8481", three = "394CB1D4-244A-472E-B156-28AADE933BFC"
private let area = CGRect(x: 0, y: 0, width: 1600, height: 1000)
private func reference(_ id: UInt32) -> WindowReference { .init(id: id, pid: 7) }
private func at(_ display: String, _ desktop: String) -> TilingDesktopLocation { .init(displayID: display, desktopID: desktop) }
private func window(_ id: UInt32?, _ app: String = "Browser", x: CGFloat = 0, tile: Int? = nil) -> TilingDeskWindow {
    .init(path: "/Applications/\(app).app", frame: TilingDeskFrame(CGRect(x: x, y: 0, width: 800, height: 1000), in: area)!, tile: tile, reference: id.map(reference))
}
private func screen(_ id: String, builtIn: Bool = false) -> TilingDeskDisplay { .init(id: id, name: id, builtIn: builtIn, aspect: 1.6) }
private func desktop(_ id: String, _ windows: [TilingDeskWindow]) -> TilingDeskDesktop { .init(id: id, ordinal: 1, windows: windows) }
private func look(_ displays: [TilingDeskDisplay], all: [TilingDesktopLocation: Int], _ visible: [TilingDesktopLocation: TilingDeskDesktop]) -> TilingDeskObservation {
    .init(displays: displays, desktops: all, visible: visible)
}
private let docked = [screen("lid", builtIn: true), screen("external")]
private let all = [at("lid", one): 1, at("external", one): 1, at("external", two): 2]
private func dockedStore() -> TilingDeskStore {
    var store = TilingDeskStore(session: "login")
    store.record(look(docked, all: all, [at("lid", one): desktop(one, [window(1)]), at("external", one): desktop(one, [window(2, x: 800)])]))
    store.record(look(docked, all: all, [at("external", two): desktop(two, [window(3), window(4, "Notes")])]))
    return store
}
private func candidate(_ id: UInt32, _ app: String = "Browser", x: CGFloat = 0) -> WindowCandidate {
    .init(reference: reference(id), path: "/Applications/\(app).app", frame: CGRect(x: x, y: 0, width: 800, height: 1000))
}
private func slot(_ window: TilingDeskWindow) -> TilingDeskMatching.Slot { .init(location: at("external", one), window: window, target: window.frame.frame(in: area)) }
private func catalog(external: [String], current: String) -> TilingDesktopCatalog {
    let frame = CGRect(x: 0, y: 0, width: 1600, height: 1000)
    return .init(displays: [.init(id: "external", number: 1, name: "external", frame: frame, visibleFrame: frame)], desktops: external.enumerated().map {
        .init(id: $1, runtimeID: UInt64($0 + 1), displayID: "external", ordinal: $0 + 1, isCurrent: $1 == current, orientation: "landscape")
    })
}

// MARK: Recording

@Test func eachDesktopIsRememberedWhileItShowsAndKeptWhileItDoesNot() throws {
    let desk = try #require(dockedStore().desks.first)
    #expect(desk.desktopCount == 3 && desk.windowCount == 4)
    #expect(desk.desktop(at: at("external", one))?.windows == [window(2, x: 800)])
    #expect(desk.desktop(at: at("external", two))?.windows.count == 2)
}

@Test func undockingDoesNotTouchTheDockedDesk() throws {
    var store = dockedStore()
    let before = store.desks[0]
    let lid = [screen("lid", builtIn: true)]
    store.record(look(lid, all: [at("lid", one): 1, at("lid", two): 2], [at("lid", one): desktop(one, [window(1), window(2), window(3)])]))
    #expect(store.desks.count == 2)
    #expect(store[before.id] == before)
    #expect(store["lid"]?.desktop(at: at("lid", two))?.visited == false)
}

@Test func aWindowSeenOnOneDesktopLeavesTheOther() {
    var store = dockedStore()
    store.record(look(docked, all: all, [at("external", one): desktop(one, [window(2), window(3)])]))
    #expect(store.desks[0].desktop(at: at("external", two))?.windows == [window(4, "Notes")])
}

@Test func anUnchangedDeskIsNotRewrittenAndAClosedDesktopGoes() {
    var store = dockedStore()
    let same = store.record(look(docked, all: all, [at("lid", one): desktop(one, [window(1)])]))
    let closed = store.record(look(docked, all: [at("lid", one): 1, at("external", one): 1], [at("lid", one): desktop(one, [window(1)])]))
    #expect(!same && closed)
    #expect(store.desks[0].desktop(at: at("external", two)) == nil)
}

@Test func recordingKeepsADesksOptionsAndForgetsTheOldestDesk() {
    var store = dockedStore()
    let id = store.desks[0].id
    store.update(id) { $0.restores = false; $0.opensApps = true }
    store.record(look(docked, all: all, [at("lid", one): desktop(one, [])]), at: .distantPast)
    #expect(store[id]?.restores == false && store[id]?.opensApps == true)
    for index in 0..<TilingDeskStore.limit {
        store.record(look([screen("\(index)")], all: [at("\(index)", one): 1], [at("\(index)", one): desktop(one, [window(1)])]))
    }
    #expect(store.desks.count == TilingDeskStore.limit && store[id] == nil)
}

@Test func windowIdentitiesEndWithTheLoginSessionButPositionsStay() throws {
    let defaults = MemoryDefaults()
    dockedStore().save(to: defaults)
    #expect(TilingDeskStore.load(from: defaults, session: "login") == dockedStore().withDates(from: TilingDeskStore.load(from: defaults, session: "login")))
    for session in ["another", nil] {
        let windows = TilingDeskStore.load(from: defaults, session: session).desks[0].displays.flatMap { $0.desktops.flatMap(\.windows) }
        #expect(windows.count == 4 && windows.allSatisfy { $0.reference == nil })
    }
    let text = String(decoding: try #require(defaults.data(forKey: TilingDeskStore.key)), as: UTF8.self)
    #expect(!text.contains("title"))
    defaults.set(Data("corrupt".utf8), forKey: TilingDeskStore.key)
    #expect(TilingDeskStore.load(from: defaults, session: "login").desks.isEmpty)
}
private extension TilingDeskStore {
    func withDates(from other: Self) -> Self { var copy = self; for index in copy.desks.indices { copy.desks[index].updated = other.desks[index].updated }; return copy }
}

@Test func damagedDesksAreDroppedWithoutLosingTheRest() {
    let defaults = MemoryDefaults()
    var store = dockedStore()
    var broken = TilingDesk(displays: [screen("broken")])
    broken.displays[0].desktops = [desktop("12", [window(1)])]
    var infinite = TilingDesk(displays: [screen("wide")])
    infinite.displays[0].desktops = [desktop(one, [window(1)])]
    infinite.displays[0].desktops[0].windows[0].frame.width = 40
    store.desks += [broken, infinite, store.desks[0]]
    store.save(to: defaults)
    #expect(TilingDeskStore.load(from: defaults, session: "login").desks.map(\.id) == [dockedStore().desks[0].id])
}

@Test func framesSurviveAResolutionChangeAndMayHangOverAnEdge() throws {
    let place = CGRect(x: -1960, y: -200, width: 960, height: 540), old = CGRect(x: -1920, y: -200, width: 1920, height: 1080)
    let frame = try #require(TilingDeskFrame(place, in: old))
    #expect(frame.frame(in: old) == place)
    #expect(frame.frame(in: CGRect(x: 0, y: 0, width: 960, height: 540)) == CGRect(x: -20, y: 0, width: 480, height: 270))
    #expect(TilingDeskFrame(place, in: .zero) == nil)
    #expect(TilingDeskFrame(CGRect(x: 90_000, y: 0, width: 10, height: 10), in: old) == nil)
}

@Test func anAppThatNeedsMoreRoomStaysOnItsDisplay() {
    let wanted = CGRect(x: 1200, y: 0, width: 400, height: 500)
    #expect(TilingDeskFrame.contained(wanted, minimum: CGSize(width: 700, height: 300), in: area) == CGRect(x: 900, y: 0, width: 700, height: 500))
    #expect(TilingDeskFrame.contained(wanted, minimum: CGSize(width: 1700, height: 300), in: area) == nil)
}

@Test func desksAreNamedByWhatIsConnected() {
    let laptop = TilingDesk(displays: [docked[0]]), office = TilingDesk(displays: docked)
    let home = TilingDesk(displays: [docked[0], screen("Studio Display")]), closed = TilingDesk(displays: [screen("Studio Display")])
    #expect(TilingDesk.title(of: laptop.displays, among: [laptop, office]) == "Laptop only")
    #expect(TilingDesk.title(of: office.displays, among: [laptop, office]) == "Docked")
    #expect(TilingDesk.title(of: home.displays, among: [laptop, office, home]) == "Studio Display")
    #expect(TilingDesk.title(of: closed.displays, among: [home, closed]) == "Studio Display only")
}

// MARK: Matching

@Test func aWindowReturnsToItsOwnPlaceEvenWhenAnotherIsNearer() {
    let slots = [slot(window(1)), slot(window(2, x: 800))]
    let result = TilingDeskMatching.match(slots, among: [candidate(2), candidate(1, x: 800)], existing: [reference(1), reference(2)], reserved: [reference(1), reference(2)]) { _ in true }
    #expect(result == [0: reference(1), 1: reference(2)])
}

@Test func onlyAClosedWindowIsReplacedAndNeverByOneThatBelongsElsewhere() {
    let slots = [slot(window(1)), slot(window(2, x: 800))]
    // Window 1 was closed. Window 2 is on a desktop nobody can see.
    let existing = Set([2, 3, 4].map(reference))
    let result = TilingDeskMatching.match(slots, among: [candidate(3), candidate(4, x: 700)], existing: existing, reserved: [reference(3)]) { _ in true }
    #expect(result == [0: reference(4)])
    #expect(TilingDeskMatching.match(slots, among: [candidate(4)], existing: existing, reserved: []) { _ in false }.isEmpty)
    #expect(TilingDeskMatching.match(slots, among: [candidate(5, "Notes")], existing: [], reserved: []) { _ in true }.isEmpty)
}

@Test func afterARestartTheNearestWindowTakesEachPlace() {
    let slots = [slot(window(nil)), slot(window(nil, x: 800))]
    let result = TilingDeskMatching.match(slots, among: [candidate(8, x: 790), candidate(9, x: 20), candidate(10, x: 3000)], existing: [], reserved: []) { _ in true }
    #expect(result == [0: reference(9), 1: reference(8)])
}

// MARK: Restoring

@Test func visibleDesktopsGoBackFirstAndOthersWaitForTheirTurn() {
    var restore = TilingDeskRestore(desk: dockedStore().desks[0], now: 100)
    let visible = [at("lid", one), at("external", one)]
    #expect(Set(restore.due(visible, windows: [], now: 100)) == Set(visible))
    for location in visible { restore.finishedPass(location, placed: 1, total: 1, missing: [], now: 100) }
    let early = restore.settle(now: 107)
    #expect(early.isEmpty && restore.waiting == [at("external", two)])
    #expect(restore.isUnfinished(at("lid", one)))
    let settled = restore.settle(now: 108)
    #expect(Set(settled) == Set(visible) && !restore.isUnfinished(at("lid", one)))
    #expect(!restore.finished(now: 9_000))
    #expect(restore.due([at("external", two)], windows: [], now: 9_000) == [at("external", two)])
    restore.finishedPass(at("external", two), placed: 1, total: 2, missing: [], now: 9_000)
    _ = restore.settle(now: 9_002)
    #expect(restore.finished(now: 9_002) && restore.total == (3, 4))
}

@Test func aDraggedWindowIsLeftAloneAndTakingOverEndsTheDesktop() {
    var restore = TilingDeskRestore(desk: dockedStore().desks[0], now: 0)
    restore.release(reference(3))
    #expect(restore.slots(for: at("external", two)) == [window(4, "Notes")])
    restore.end([at("external", two), at("nowhere", one)])
    #expect(restore.due([at("external", two)], windows: [reference(3), reference(4)], now: 1).isEmpty)
    #expect(restore.waiting.count == 2)
}

@Test func aWindowThatWasElsewhereIsCollectedForAShortWhile() {
    let external = at("external", one)
    var restore = TilingDeskRestore(desk: dockedStore().desks[0], now: 0)
    restore.finishedPass(external, placed: 0, total: 1, missing: [reference(2)], now: 0)
    _ = restore.settle(now: 10)
    #expect(restore.due([external], windows: [reference(9)], now: 20).isEmpty)
    #expect(restore.due([external], windows: [reference(2)], now: 20) == [external])
    #expect(restore.slots(for: external) == [window(2, x: 800)])
    #expect(restore.due([external], windows: [reference(2)], now: 200).isEmpty)
    restore.finishedPass(external, placed: 1, total: 1, missing: [], now: 20)
    #expect(restore.result(for: external)?.placed == 1)
    #expect(restore.due([external], windows: [reference(2)], now: 21).isEmpty)
}

@Test func standInsAreOnlyChosenOnTheFirstLookUnlessTheAppWasOpened() {
    let lid = at("lid", one)
    var restore = TilingDeskRestore(desk: dockedStore().desks[0], now: 0)
    #expect(restore.allowsReplacement(for: window(1), at: lid))
    restore.finishedPass(lid, placed: 0, total: 1, missing: [], now: 0)
    #expect(!restore.allowsReplacement(for: window(1), at: lid))
    restore.opened("/Applications/Browser.app")
    #expect(restore.allowsReplacement(for: window(1), at: lid))
}

@Test func aDesktopWithANewIdentityIsMatchedOnlyWhenThereIsNoDoubt() {
    let restore = TilingDeskRestore(desk: dockedStore().desks[0], now: 0)
    func saved(_ ids: [String], _ current: String) -> TilingDesktopLocation? {
        let catalog = catalog(external: ids, current: current)
        return restore.saved(for: catalog.currentDesktop(for: "external")!, in: catalog)
    }
    #expect(saved([one, two], two) == at("external", two))
    #expect(saved([one, three], three) == at("external", two))
    #expect(saved([three, UUID().uuidString], three) == nil)
    #expect(saved([one, two, three], three) == nil)
}

@Test func onlyWindowsOnScreenCountAsStillGoingBack() {
    var progress = TilingDeskProgress(rows: [.init(id: "a", name: "A", builtIn: false, state: .done(placed: 1, total: 2))], otherDesktops: 2)
    #expect(!progress.placing)
    progress.rows.append(.init(id: "b", name: "B", builtIn: true, state: .next))
    #expect(progress.placing)
}
