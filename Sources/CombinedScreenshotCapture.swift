import AppKit

/// macOS handles the capture and image transfer. DeskWisp receives a URL and exit status.
@MainActor final class CombinedScreenshotCapture {
    private let thumbnail = ScreenshotThumbnail()
    private var task: Task<Void, Never>?
    private var process: Process?
    private var activeDestination: ScreenshotFileDestination?
    private var requestID: UUID?

    var isCapturing: Bool { task != nil }

    func dismissThumbnail() { thumbnail.dismiss() }

    func cancel() {
        requestID = nil
        task?.cancel()
        task = nil
        if let process, process.isRunning { process.terminate() }
        process = nil
        // applicationWillTerminate can be the last main-actor callback we receive.
        activeDestination?.discard()
        activeDestination = nil
        dismissThumbnail()
    }

    func start(at point: CGPoint, onStatus: @escaping (String) -> Void) {
        guard task == nil else {
            onStatus("Finish the current screenshot or press Escape.")
            return
        }
        dismissThumbnail()
        let id = UUID()
        requestID = id
        task = Task {
            defer {
                if requestID == id { task = nil; process = nil; activeDestination = nil; requestID = nil }
            }
            do {
                let hasAccess = await ScreenshotSystem.hasCaptureAccess()
                try Task.checkCancellation()
                guard hasAccess else {
                    onStatus("Allow DeskWisp in Screen & System Audio Recording in System Settings, then try again.")
                    return
                }
                let destination = try await Task.detached(priority: .userInitiated) {
                    try ScreenshotFileDestination.prepare()
                }.value
                defer { destination.discard() }
                try Task.checkCancellation()
                activeDestination = destination

                let capture = Process()
                capture.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
                capture.arguments = destination.captureArguments
                onStatus("Select a region, or press Space to choose a window. Escape cancels.")
                let status = try await run(capture)
                try Task.checkCancellation()
                guard status == 0 else {
                    onStatus("Capture ended without saving a screenshot.")
                    return
                }

                let thumbnailPoint = CGEvent(source: nil)?.location ?? point
                let clipboardVersion = NSPasteboard.general.changeCount
                let savedURL = try await Task.detached(priority: .userInitiated) {
                    try destination.commit()
                }.value
                try Task.checkCancellation()
                let copy = ScreenshotClipboard.process(for: savedURL, board: .general, changeCount: clipboardVersion)
                let copyStatus = try? await run(copy)
                try Task.checkCancellation()
                thumbnail.show(fileURL: savedURL, nearQuartzPoint: thumbnailPoint)
                onStatus(copyStatus == 0 ? "Copied and saved. Click the thumbnail to open the file in Preview."
                         : "Screenshot saved. The clipboard could not be updated.")
            } catch {
                if !Task.isCancelled { onStatus(error.localizedDescription) }
            }
        }
    }

    private func run(_ child: Process) async throws -> Int32 {
        process = child
        // The helper never returns file paths, pixels, or pasteboard data to the app.
        child.standardOutput = FileHandle.nullDevice
        child.standardError = FileHandle.nullDevice
        return try await withCheckedThrowingContinuation { continuation in
            child.terminationHandler = { continuation.resume(returning: $0.terminationStatus) }
            do { try child.run() }
            catch { continuation.resume(throwing: error) }
        }
    }
}
