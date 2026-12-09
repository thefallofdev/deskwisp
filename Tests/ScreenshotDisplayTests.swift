import Testing
import Cocoa
#if SWIFT_PACKAGE
@testable import DeskWispCore
#endif

@Test func fullScreenCaptureUsesTheDisplayUnderThePointerInQuartzCoordinates() {
    let laptop = ScreenshotDisplay(id: 12, bounds: CGRect(x: 0, y: 0, width: 1440, height: 900))
    let left = ScreenshotDisplay(id: 82, bounds: CGRect(x: -1920, y: -500, width: 1920, height: 1080))
    let above = ScreenshotDisplay(id: 41, bounds: CGRect(x: 0, y: -1080, width: 1920, height: 1080))
    let connected = [laptop, above, left]
    #expect(ScreenshotDisplay.at(.zero, in: connected) == laptop)
    #expect(ScreenshotDisplay.at(CGPoint(x: 0, y: -1), in: connected) == above)
    #expect(ScreenshotDisplay.at(CGPoint(x: -1, y: -1), in: connected) == left)
    #expect(ScreenshotDisplay.at(CGPoint(x: -1, y: 800), in: connected) == nil)
    #expect(ScreenshotDisplay.at(.zero, in: []) == nil)
    #expect(left.captureArguments(for: .file, in: connected) == ["-D3", "-p", "-u"])
    #expect(above.captureArguments(for: .clipboard, in: connected) == ["-D2", "-c"])
    #expect(left.captureArguments(for: .clipboard, in: [laptop, left]) == ["-D2", "-c"])
    #expect(left.captureArguments(for: .file, in: [laptop, above]) == nil)
    #expect(left.captureArguments(for: .clipboardAndFile, in: connected) == nil)
}
