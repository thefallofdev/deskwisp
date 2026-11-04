import Testing
import Foundation
#if SWIFT_PACKAGE
@testable import DeskWispCore
#endif

@Test func visibleInteractiveDeskWispWindowsBlockExternalHoverWithoutAnyIdentifier() {
    let settings = TilingPointerOcclusion.Window(frame: CGRect(x: 100, y: 200, width: 620, height: 720), isVisible: true, ignoresMouseEvents: false)
    #expect(TilingPointerOcclusion.blocksExternalHitTest(at: CGPoint(x: 350, y: 500), ownWindows: [settings]))
    #expect(!TilingPointerOcclusion.blocksExternalHitTest(at: CGPoint(x: 50, y: 500), ownWindows: [settings]))
    // AppKit may report a window number beyond UInt32, as in the three live
    // crashes. This snapshot needs only native frame and interaction state.
    #expect(!TilingPointerOcclusion.blocksExternalHitTest(at: CGPoint(x: 350, y: 500), ownWindows: []))
}

@Test func hiddenSettingsAndClickThroughDecorationsDoNotBlockExternalHover() {
    let frame = CGRect(x: 100, y: 200, width: 620, height: 720)
    let hidden = TilingPointerOcclusion.Window(frame: frame, isVisible: false, ignoresMouseEvents: false)
    let border = TilingPointerOcclusion.Window(frame: frame, isVisible: true, ignoresMouseEvents: true)
    let hiddenDecoration = TilingPointerOcclusion.Window(frame: frame, isVisible: false, ignoresMouseEvents: true)
    let point = CGPoint(x: 350, y: 500)
    #expect(!TilingPointerOcclusion.blocksExternalHitTest(at: point, ownWindows: [hidden, border, hiddenDecoration]))
    let popover = TilingPointerOcclusion.Window(frame: CGRect(x: 300, y: 450, width: 240, height: 300), isVisible: true, ignoresMouseEvents: false)
    #expect(TilingPointerOcclusion.blocksExternalHitTest(at: point, ownWindows: [hidden, border, popover]))
}

@Test func ownWindowOcclusionUsesAppKitCoordinatesAcrossNegativeAndStackedDisplays() {
    let leftDisplayPanel = TilingPointerOcclusion.Window(frame: CGRect(x: -1800, y: 100, width: 600, height: 700), isVisible: true, ignoresMouseEvents: false)
    let lowerDisplayPanel = TilingPointerOcclusion.Window(frame: CGRect(x: 300, y: -1100, width: 600, height: 700), isVisible: true, ignoresMouseEvents: false)
    let frames = [leftDisplayPanel, lowerDisplayPanel]
    #expect(TilingPointerOcclusion.blocksExternalHitTest(at: CGPoint(x: -1500, y: 400), ownWindows: frames))
    #expect(TilingPointerOcclusion.blocksExternalHitTest(at: CGPoint(x: 500, y: -800), ownWindows: frames))
    #expect(!TilingPointerOcclusion.blocksExternalHitTest(at: CGPoint(x: 500, y: 800), ownWindows: frames))
    #expect(!TilingPointerOcclusion.blocksExternalHitTest(at: CGPoint(x: -900, y: 400), ownWindows: frames))
}

@Test func showingOwnControlsBlocksAnExternalHitTestStartedBeforeTheyAppeared() {
    let ownWindow = TilingPointerOcclusion.Window(frame: CGRect(x: 100, y: 200, width: 620, height: 720), isVisible: true, ignoresMouseEvents: false)
    let point = CGPoint(x: 350, y: 500)
    #expect(!TilingPointerOcclusion.blocksExternalHitTest(at: point, ownWindows: []))
    // A keyboard-opened panel may appear while the CG query is running. A
    // fresh main-actor snapshot must suppress its pending automatic action.
    #expect(TilingPointerOcclusion.blocksExternalHitTest(at: point, ownWindows: [ownWindow]))
}
