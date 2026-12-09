import AppKit
import Testing
#if SWIFT_PACKAGE
@testable import DeskWispCore
#endif

// Use an isolated pasteboard and generated image. This exercises the same helper
// and file handoff as a real shortcut without capturing a desktop or reading the user's pasteboard.
@Test func combinedRegionScreenshotPublishesAPasteableImageAndKeepsTheFile() throws {
    let manager = FileManager.default
    let folder = manager.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    try manager.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? manager.removeItem(at: folder) }
    let capture = try ScreenshotFileDestination.prepare(preferences: [:], desktop: folder)
    let bitmap = try #require(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 32, pixelsHigh: 16,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
    let png = try #require(bitmap.representation(using: .png, properties: [:]))
    try png.write(to: capture.stagedURL)
    let file = try capture.commit()

    let board = NSPasteboard.withUniqueName()
    defer { board.releaseGlobally() }
    let copy = ScreenshotClipboard.process(for: file, board: board.name, changeCount: board.changeCount)
    try copy.run()
    copy.waitUntilExit()
    #expect(copy.terminationStatus == 0)
    #expect(try Data(contentsOf: file) == png)
    // Once the script exits the pasteboard owns the image independently of the saved file.
    try manager.removeItem(at: file)
    let image = try #require(NSImage(pasteboard: board))
    #expect(image.size == NSSize(width: 32, height: 16))

    let missing = ScreenshotClipboard.process(for: file, board: board.name, changeCount: board.changeCount)
    missing.standardError = FileHandle.nullDevice
    try missing.run()
    missing.waitUntilExit()
    #expect(missing.terminationStatus != 0)
    #expect(NSImage(pasteboard: board)?.size == image.size)

    let oldCount = board.changeCount
    board.clearContents()
    board.setString("newer copy", forType: .string)
    try png.write(to: file)
    let staleCopy = ScreenshotClipboard.process(for: file, board: board.name, changeCount: oldCount)
    staleCopy.standardError = FileHandle.nullDevice
    try staleCopy.run()
    staleCopy.waitUntilExit()
    #expect(staleCopy.terminationStatus != 0)
    #expect(board.string(forType: .string) == "newer copy")
}

@Test func combinedOutputCanBeSavedForRegionAndWindowOnly() throws {
    var settings = ScreenshotPreferences(enabled: true)
    settings.bindings[0].output = .clipboardAndFile
    let saved = try JSONDecoder().decode(ScreenshotPreferences.self, from: JSONEncoder().encode(settings))
    #expect(saved.binding(code: 21, flags: [.maskShift, .maskCommand])?.output == .clipboardAndFile)
    #expect(saved.binding(code: 20, flags: [.maskShift, .maskCommand])?.output == .file)
    settings.bindings[1].output = .clipboardAndFile
    #expect(settings.problem != nil)
}
