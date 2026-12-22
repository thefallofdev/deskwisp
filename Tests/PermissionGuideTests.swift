import CoreGraphics
import Testing
#if SWIFT_PACKAGE
@testable import DeskWispCore
#endif

private let card = CGSize(width: 404, height: 104)
private let laptop = CGRect(x: 0, y: 0, width: 1440, height: 870)

@Test func permissionCardSitsBelowSystemSettingsWhenThereIsRoom() {
    let settings = CGRect(x: 360, y: 200, width: 720, height: 600)
    let result = PermissionGuideGeometry.placement(card: card, settings: settings, visible: laptop)
    #expect(result.side == .below)
    #expect(result.frame.maxY == settings.minY - PermissionGuideGeometry.gap)
    #expect(result.frame.midX == PermissionGuideGeometry.listArea(settings).midX)
}

@Test func permissionCardMovesBesideATallWindow() {
    let right = PermissionGuideGeometry.placement(card: card, settings: CGRect(x: 100, y: 40, width: 720, height: 800), visible: laptop)
    #expect(right.side == .right)
    let left = PermissionGuideGeometry.placement(card: card, settings: CGRect(x: 700, y: 40, width: 720, height: 800), visible: laptop)
    #expect(left.side == .left)
}

@Test func permissionCardStaysOnScreenWhenNothingFitsOutside() {
    let result = PermissionGuideGeometry.placement(card: card, settings: laptop, visible: laptop)
    #expect(result.side == .inside)
    #expect(laptop.contains(result.frame))
}

@Test func permissionCardStaysOnItsOwnDisplay() {
    let second = CGRect(x: -1920, y: -200, width: 1920, height: 1055)
    for x in stride(from: -2300.0, through: -100, by: 150) {
        for y in stride(from: -500.0, through: 700, by: 150) {
            let result = PermissionGuideGeometry.placement(card: card, settings: CGRect(x: x, y: y, width: 720, height: 600), visible: second)
            #expect(second.contains(result.frame), "\(x), \(y)")
        }
    }
}

@Test func settingsBoundsConvertFromTheTopOfThePrimaryDisplay() {
    let above = PermissionGuideGeometry.appKitFrame(CGRect(x: 10, y: -500, width: 700, height: 400), primaryHeight: 900)
    #expect(above == CGRect(x: 10, y: 1000, width: 700, height: 400))
}
