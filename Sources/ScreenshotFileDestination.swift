import Darwin
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Owns the private output path for exactly one native region or window capture.
final class ScreenshotFileDestination {
    let stagedURL: URL
    let captureArguments: [String]
    private let folder: URL
    private var stagingDirectory: URL?
    private let lock = NSLock()

    private enum Failure: LocalizedError {
        case invalidLocation, unavailableFolder, unsupportedFormat, noCapture
        var errorDescription: String? {
            switch self {
            case .invalidLocation: "Choose a screenshot save folder in the macOS screenshot toolbar."
            case .unavailableFolder: "The screenshot save folder is unavailable or cannot be written to."
            case .unsupportedFormat: "The configured screenshot file format is unavailable."
            case .noCapture: "The screenshot was not saved."
            }
        }
    }

    static func prepare() throws -> ScreenshotFileDestination {
        let domain = "com.apple.screencapture" as CFString
        CFPreferencesAppSynchronize(domain)
        var preferences: [String: Any] = [:]
        for key in ["location-screenshot", "location", "type", "captureHDR"] {
            preferences[key] = CFPreferencesCopyAppValue(key as CFString, domain)
        }
        let desktop = try FileManager.default.url(for: .desktopDirectory, in: .userDomainMask,
                                                  appropriateFor: nil, create: false)
        return try prepare(preferences: preferences, desktop: desktop)
    }

    static func prepare(preferences: [String: Any], desktop: URL) throws -> ScreenshotFileDestination {
        let location = preferences["location-screenshot"] ?? preferences["location"]
        var folder = try location.map(resolveFolder) ?? desktop
        let manager = FileManager.default
        guard folder.isFileURL, folder.path.hasPrefix("/"), !folder.path.contains("\0") else {
            throw Failure.invalidLocation
        }
        if (try? folder.resourceValues(forKeys: [.isAliasFileKey]).isAliasFile) == true {
            folder = try URL(resolvingAliasFileAt: folder, options: [.withoutUI, .withoutMounting])
        }
        var isDirectory: ObjCBool = false
        guard manager.fileExists(atPath: folder.path, isDirectory: &isDirectory), isDirectory.boolValue,
              manager.isWritableFile(atPath: folder.path) else { throw Failure.unavailableFolder }

        let hdr = (preferences["captureHDR"] as? NSNumber)?.boolValue == true
        let format = hdr ? "heic" : (preferences["type"] as? String ?? "png").lowercased()
        // Only use a leaf extension that Image I/O can actually encode on this system.
        let encoders = CGImageDestinationCopyTypeIdentifiers() as? [String] ?? []
        guard !format.isEmpty, format.utf8.allSatisfy({ (97...122).contains($0) || (48...57).contains($0) }),
              let type = UTType(filenameExtension: format), type == .pdf || encoders.contains(type.identifier) else {
            throw Failure.unsupportedFormat
        }
        let staging = try manager.url(for: .itemReplacementDirectory, in: .userDomainMask,
                                      appropriateFor: folder, create: true)
        do {
            try manager.setAttributes([.posixPermissions: 0o700], ofItemAtPath: staging.path)
            return ScreenshotFileDestination(folder: folder, staging: staging, format: format, hdr: hdr)
        } catch {
            try? manager.removeItem(at: staging)
            throw error
        }
    }

    private static func resolveFolder(_ value: Any) throws -> URL {
        if let data = value as? Data {
            var stale = false
            return try URL(resolvingBookmarkData: data, options: [.withoutUI, .withoutMounting],
                           relativeTo: nil, bookmarkDataIsStale: &stale)
        }
        if let url = value as? URL, url.isFileURL { return url }
        guard let string = value as? String, !string.contains("\0") else { throw Failure.invalidLocation }
        if string.hasPrefix("file:"), let url = URL(string: string), url.isFileURL { return url }
        let path = (string as NSString).expandingTildeInPath
        guard path.hasPrefix("/") else { throw Failure.invalidLocation }
        return URL(fileURLWithPath: path, isDirectory: true)
    }

    private init(folder: URL, staging: URL, format: String, hdr: Bool) {
        self.folder = folder
        stagingDirectory = staging
        stagedURL = staging.appendingPathComponent("Capture").appendingPathExtension(format)
        captureArguments = ["-i"] + (hdr ? ["-H"] : []) + ["-t", format, stagedURL.path]
    }

    deinit { discard() }

    func discard() {
        lock.withLock { removeStagingDirectory() }
    }

    private func removeStagingDirectory() {
        guard let staging = stagingDirectory else { return }
        stagingDirectory = nil
        try? FileManager.default.removeItem(at: staging)
    }

    func commit(at date: Date = Date()) throws -> URL {
        // Pause or Quit can discard the private directory while the capture is finishing.
        lock.lock()
        defer { lock.unlock() }
        guard stagingDirectory != nil else { throw Failure.noCapture }
        defer { removeStagingDirectory() }
        var info = stat()
        guard lstat(stagedURL.path, &info) == 0, (info.st_mode & S_IFMT) == S_IFREG, info.st_size > 0 else {
            throw Failure.noCapture
        }
        let timestamp = DateFormatter()
        timestamp.locale = Locale(identifier: "en_US_POSIX")
        timestamp.dateFormat = "yyyy-MM-dd 'at' HH.mm.ss"
        let base = "Screenshot " + timestamp.string(from: date)
        var number = 1
        while true {
            let name = number == 1 ? base : "\(base) (\(number))"
            let final = folder.appendingPathComponent(name).appendingPathExtension(stagedURL.pathExtension)
            // A concurrent capture or an existing user file can win this name. Never replace it.
            if renamex_np(stagedURL.path, final.path, UInt32(RENAME_EXCL)) == 0 { return final }
            let error = errno
            if [ENOENT, ENOTDIR, EACCES, EROFS].contains(error) { throw Failure.unavailableFolder }
            guard error == EEXIST else { throw NSError(domain: NSPOSIXErrorDomain, code: Int(error)) }
            number += 1
        }
    }
}
