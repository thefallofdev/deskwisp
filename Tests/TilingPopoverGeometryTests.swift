import Foundation
import Testing
#if SWIFT_PACKAGE
@testable import DeskWispCore
#endif

@Suite("Menu popover sizing")
struct TilingPopoverGeometryTests {
    @Test func firstMeasurementIsBoundedBelowTheStatusButton() {
        let visible = CGRect(x: 0, y: 40, width: 1512, height: 917)
        let anchor = CGRect(x: 1300, y: 957, width: 28, height: 25)
        let size = TilingPopoverGeometry.contentSize(fitting: CGSize(width: 340, height: 2000), below: anchor, in: visible)
        #expect(size == CGSize(width: 340, height: 640))
        #expect(anchor.origin.y - size.height - TilingPopoverGeometry.verticalChrome >= visible.origin.y)
    }

    @Test(arguments: [CGFloat(0), -1080, 1200])
    func shortScreenScrollsInsteadOfExtendingAboveItsTop(originY: CGFloat) {
        let visible = CGRect(x: -1280, y: originY + 32, width: 1280, height: 543)
        let anchor = CGRect(x: -100, y: originY + 575, width: 24, height: 25)
        let size = TilingPopoverGeometry.contentSize(fitting: CGSize(width: 340, height: 620), below: anchor, in: visible)
        #expect(size.width == 340)
        #expect(size.height == 511)
        #expect(anchor.origin.y - size.height - TilingPopoverGeometry.verticalChrome >= visible.origin.y)
    }

    @Test func naturalHeightIsMeasuredBeforeTheFirstShow() {
        let visible = CGRect(x: 0, y: 0, width: 1920, height: 1055)
        let anchor = CGRect(x: 1700, y: 1055, width: 24, height: 25)
        let desired = CGSize(width: 340, height: 552.25)
        #expect(TilingPopoverGeometry.contentSize(fitting: desired, below: anchor, in: visible) == CGSize(width: 340, height: 553))
    }

    @Test func anchorSelectsTheActualStatusButtonDisplayAcrossStackedScreens() {
        let screens = [CGRect(x: 0, y: 1080, width: 1920, height: 1080),
                       CGRect(x: 0, y: 0, width: 1920, height: 1080),
                       CGRect(x: -1280, y: -600, width: 1280, height: 600)]
        #expect(TilingPopoverGeometry.screenIndex(containing: CGRect(x: 1700, y: 1055, width: 24, height: 25), in: screens) == 1)
        #expect(TilingPopoverGeometry.screenIndex(containing: CGRect(x: -100, y: -25, width: 24, height: 25), in: screens) == 2)
    }

    @Test func narrowDisplayKeepsTheEntireViewportOnScreen() {
        let visible = CGRect(x: 1920, y: 0, width: 320, height: 1000)
        let anchor = CGRect(x: 2150, y: 1000, width: 24, height: 25)
        let size = TilingPopoverGeometry.contentSize(fitting: CGSize(width: 340, height: 600), below: anchor, in: visible)
        #expect(size == CGSize(width: 304, height: 600))
    }

    @Test func unsettledSwiftUISizeUsesAFiniteViewport() {
        let visible = CGRect(x: 0, y: 0, width: 1440, height: 875)
        let anchor = CGRect(x: 1300, y: 875, width: 24, height: 25)
        let size = TilingPopoverGeometry.contentSize(fitting: CGSize(width: CGFloat.nan, height: CGFloat.infinity), below: anchor, in: visible)
        #expect(size == TilingPopoverGeometry.maximumSize)
    }
}
