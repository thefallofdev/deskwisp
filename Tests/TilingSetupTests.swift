import Testing
import Foundation
#if SWIFT_PACKAGE
@testable import DeskWispCore
#endif

/// Settings kept in memory. A named suite leaves a file behind on the Mac that
/// ran the tests, even after its contents are removed.
final class MemoryDefaults: UserDefaults {
    private var values: [String: Any] = [:]
    override func object(forKey key: String) -> Any? { values[key] }
    override func data(forKey key: String) -> Data? { values[key] as? Data }
    override func dictionary(forKey key: String) -> [String: Any]? { values[key] as? [String: Any] }
    override func bool(forKey key: String) -> Bool { values[key] as? Bool ?? false }
    override func set(_ value: Any?, forKey key: String) { values[key] = value }
    override func set(_ value: Bool, forKey key: String) { values[key] = value }
    override func removeObject(forKey key: String) { values[key] = nil }
}

private let oldSetup = """
[{"id":"6D2CBC00-931A-4409-AA46-18FDB4C24B51","name":"Docked","displays":[
 {"id":"lid","name":"Built-in Retina Display","settings":{},"tiles":[],"desktops":[
  {"id":"native-default","ordinal":1,"settings":{},"verifiedVisibleCapture":true,
   "tiles":[["/Applications/Browser.app","/Applications/Browser.app"],["/System/Applications/Notes.app"]],
   "normalizedFrames":[{"x":0,"y":0,"width":0.5,"height":1},{"x":0.5,"y":0,"width":0.5,"height":1}]}]},
 {"id":"external","name":"Studio Display","settings":{},"tiles":[],"desktops":[
  {"id":"E73E0637-205C-4DC5-9D42-75AA940D8481","ordinal":1,"settings":{},"verifiedVisibleCapture":true,"tiles":[],"normalizedFrames":[]}]}]}]
"""

@Test func setupsFromEarlierVersionsBecomeDesksOnce() throws {
    let defaults = MemoryDefaults()
    defaults.set(Data(oldSetup.utf8), forKey: TilingSetup.key)
    var store = TilingDeskStore.load(from: defaults, session: "login")
    let desk = try #require(store.desks.first)
    #expect(store.desks.count == 1 && desk.id == TilingDesk.id(["external", "lid"]))
    #expect(desk.windowCount == 3 && desk.desktopCount == 2)
    #expect(desk.displays[0].builtIn && !desk.displays[1].builtIn)
    #expect(desk.displays[0].desktops[0].windows.map(\.tile) == [0, 0, 1])
    #expect(desk.displays[0].desktops[0].windows.allSatisfy { $0.reference == nil })
    // Forgetting a desk must not bring the old setup back at the next launch.
    store.desks = []; store.save(to: defaults)
    #expect(TilingDeskStore.load(from: defaults, session: "login").desks.isEmpty)
    #expect(defaults.data(forKey: TilingSetup.key) == Data(oldSetup.utf8))
}

@Test func setupsThatCannotNameTheirDesktopsAreLeftAlone() throws {
    var object = try #require(JSONSerialization.jsonObject(with: Data(oldSetup.utf8)) as? [[String: Any]])
    var displays = try #require(object[0]["displays"] as? [[String: Any]])
    displays[1].removeValue(forKey: "desktops"); object[0]["displays"] = displays
    let defaults = MemoryDefaults()
    defaults.set(try JSONSerialization.data(withJSONObject: object), forKey: TilingSetup.key)
    #expect(TilingDeskStore.load(from: defaults, session: nil).desks.isEmpty)
    defaults.set(Data("corrupt".utf8), forKey: TilingSetup.key)
    #expect(TilingDeskStore.load(from: defaults, session: nil).desks.isEmpty)
}
