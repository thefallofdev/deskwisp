import Foundation
import Testing
#if SWIFT_PACKAGE
@testable import DeskWispCore
#endif

private func withCaptureFolder(_ test: (URL) throws -> Void) throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: folder) }
    try test(folder)
}

@Test func regionCaptureUsesExactStagedFileAndNeverOverwritesAnExistingCapture() throws {
    try withCaptureFolder { folder in
        let values: [String: Any] = ["location-screenshot": folder.path, "location": "/unavailable", "type": "JPEG"]
        let first = try ScreenshotFileDestination.prepare(preferences: values, desktop: folder)
        let second = try ScreenshotFileDestination.prepare(preferences: values, desktop: folder)
        #expect(first.stagedURL != second.stagedURL)
        #expect(first.captureArguments == ["-i", "-t", "jpeg", first.stagedURL.path])
        let privateFolder = first.stagedURL.deletingLastPathComponent().path
        #expect(try FileManager.default.attributesOfItem(atPath: privateFolder)[.posixPermissions] as? Int == 0o700)
        let firstBytes = Data([1, 2, 3])
        let secondBytes = Data([4, 5, 6])
        try firstBytes.write(to: first.stagedURL)
        try secondBytes.write(to: second.stagedURL)
        let time = Date()
        let savedFirst = try first.commit(at: time)
        let savedSecond = try second.commit(at: time)
        #expect(savedFirst.deletingLastPathComponent().standardizedFileURL == folder.standardizedFileURL)
        #expect(savedFirst != savedSecond)
        #expect(savedSecond.lastPathComponent.hasSuffix(" (2).jpeg"))
        #expect(try Data(contentsOf: savedFirst) == firstBytes)
        #expect(try Data(contentsOf: savedSecond) == secondBytes)
        #expect(!FileManager.default.fileExists(atPath: privateFolder))
    }
}

@Test func regionCaptureResolvesBookmarkAndHDRWithoutChangingTheNativePreferences() throws {
    try withCaptureFolder { folder in
        let bookmark = try folder.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil)
        let dest = try ScreenshotFileDestination.prepare(preferences: ["location": bookmark, "captureHDR": true, "type": "png"], desktop: folder)
        #expect(dest.captureArguments == ["-i", "-H", "-t", "heic", dest.stagedURL.path])
        #expect(dest.stagedURL.pathExtension == "heic")
        let staging = dest.stagedURL.deletingLastPathComponent()
        try Data([8, 9]).write(to: dest.stagedURL)
        dest.discard()
        #expect(!FileManager.default.fileExists(atPath: staging.path))
        #expect(throws: (any Error).self) { try dest.commit() }
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path).isEmpty)
    }
}

@Test func regionCaptureFailsOnInvalidConfiguredFolderOrFormatAndEmptyNativeOutput() throws {
    try withCaptureFolder { folder in
        for badLocation in [folder.appendingPathComponent("missing").path, "relative/path"] {
            #expect(throws: (any Error).self) {
                try ScreenshotFileDestination.prepare(preferences: ["location-screenshot": badLocation, "location": folder.path], desktop: folder)
            }
        }
        #expect(throws: (any Error).self) {
            try ScreenshotFileDestination.prepare(preferences: ["type": "../png"], desktop: folder)
        }
        let dest = try ScreenshotFileDestination.prepare(preferences: [:], desktop: folder)
        #expect(dest.stagedURL.pathExtension == "png")
        try Data().write(to: dest.stagedURL)
        #expect(throws: (any Error).self) { try dest.commit() }
        #expect(!FileManager.default.fileExists(atPath: dest.stagedURL.deletingLastPathComponent().path))
    }
}
