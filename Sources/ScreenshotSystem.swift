import Cocoa

struct ScreenshotDisplay: Equatable {
    let id: CGDirectDisplayID
    let bounds: CGRect

    static func active() -> [Self] {
        var count: UInt32 = 0
        guard CGGetActiveDisplayList(0, nil, &count) == .success, count > 0 else { return [] }
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        guard CGGetActiveDisplayList(count, &ids, &count) == .success else { return [] }
        // screencapture numbers drawable displays in Quartz order, starting at 1.
        return ids.prefix(Int(count)).filter { CGDisplayMirrorsDisplay($0) == kCGNullDirectDisplay }
            .map { Self(id: $0, bounds: CGDisplayBounds($0)) }
    }

    static func at(_ point: CGPoint, in displays: [Self]) -> Self? {
        displays.first { $0.bounds.contains(point) }
    }

    func captureArguments(for output: ScreenshotOutput, in displays: [Self]) -> [String]? {
        guard let index = displays.firstIndex(where: { $0.id == id }) else { return nil }
        let target = "-D\(index + 1)"
        switch output {
        case .clipboard: return [target, "-c"]
        case .file: return [target, "-p", "-u"]
        case .clipboardAndFile: return nil
        }
    }
}

enum ScreenshotSystem {
    private static let domain = "com.apple.screencapture" as CFString
    static func read() -> ScreenshotSystemSnapshot {
        CFPreferencesAppSynchronize(domain)
        return .init(target: CFPreferencesCopyAppValue("target" as CFString, domain) as? String,
                     thumbnail: CFPreferencesCopyAppValue("show-thumbnail" as CFString, domain) as? Bool,
                     screenshotTarget: CFPreferencesCopyAppValue("target-screenshot" as CFString, domain) as? String)
    }
    @discardableResult static func write(_ snapshot: ScreenshotSystemSnapshot) -> Bool {
        CFPreferencesSetAppValue("target" as CFString, snapshot.target as CFPropertyList?, domain)
        CFPreferencesSetAppValue("show-thumbnail" as CFString, snapshot.thumbnail as CFPropertyList?, domain)
        CFPreferencesSetAppValue("target-screenshot" as CFString, snapshot.screenshotTarget as CFPropertyList?, domain)
        guard CFPreferencesAppSynchronize(domain) else { return false }
        // SystemUIServer listens for this notification to refresh its capture preferences.
        DistributedNotificationCenter.default().postNotificationName(Notification.Name("com.apple.screencapture.prefschanged"), object: nil, userInfo: nil, deliverImmediately: true)
        let actual = read()
        return actual.target == snapshot.target && actual.thumbnail == snapshot.thumbnail && actual.screenshotTarget == snapshot.screenshotTarget
    }
    static func prepareFilePreviews() -> Bool {
        let previous = read()
        if write(.init(target: "file", thumbnail: true, screenshotTarget: "file")) { return true }
        _ = write(previous)
        return false
    }

    // Access is requested only for an explicit capture. Keep the prompt off the input tap
    // and let the user retry after granting access so it captures the scene they choose.
    static func hasCaptureAccess() async -> Bool {
        await withTaskGroup(of: Bool.self) { group in
            group.addTask {
                guard !Task.isCancelled else { return false }
                if CGPreflightScreenCaptureAccess() { return true }
                guard !Task.isCancelled else { return false }
                _ = CGRequestScreenCaptureAccess()
                return false
            }
            return await group.next() ?? false
        }
    }

    @MainActor static func capture(_ display: ScreenshotDisplay, output: ScreenshotOutput,
                                   onClipboardLaunch: @escaping (Process) -> Void,
                                   onFailure: @escaping @MainActor (String) -> Void) -> Task<Void, Never> {
        Task {
            guard !Task.isCancelled else { return }
            let hasAccess = await hasCaptureAccess()
            guard !Task.isCancelled else { return }
            guard hasAccess else {
                onFailure("Allow DeskWisp in Screen & System Audio Recording in System Settings, then try the shortcut again.")
                return
            }
            if output == .file, !read().filePreviewsReady {
                onFailure("macOS screenshot settings changed. Choose Repair file previews in Screenshots.")
                return
            }
            // Re-resolve the key-down target after queuing. A disconnected display
            // has no current ordinal, and an attached display's ordinal can change.
            guard let arguments = display.captureArguments(for: output, in: ScreenshotDisplay.active()) else {
                onFailure("The capture display disconnected. Try the shortcut again.")
                return
            }
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
            process.arguments = arguments
            process.terminationHandler = { process in
                guard process.terminationStatus != 0 else { return }
                Task { @MainActor in
                    onFailure("macOS couldn’t capture this display. Check DeskWisp’s Screen & System Audio Recording access in System Settings.")
                }
            }
            do {
                // No suspension between the final validity check and launch on the main actor.
                try process.run()
                if output == .clipboard { onClipboardLaunch(process) }
            } catch {
                onFailure("Couldn’t start the macOS screenshot tool. Try the shortcut again.")
            }
        }
    }
}
