import Cocoa
import Observation
import ApplicationServices

struct TiledWindowChoice: Identifiable {
    let id: WindowReference
    let name: String
    let path: String
    let displayID: String
    let tile: Int?
    let stackCount: Int
    let isFloating: Bool
}
struct TilingLearnedSize: Identifiable {
    let path: String
    let name: String
    let size: CGSize
    var id: String { path }
}

// Window event handling is separate from DeskWisp's input event tap. No tiling
// operation runs on the immediate mouse/scroll/Spaces callback path.
@MainActor @Observable final class TilingController {
    var preferences: TilingPreferences {
        didSet {
            guard !updatingPreferences else { return }
            if monitoring, let data = try? JSONEncoder().encode(preferences.validated) { defaults.set(data, forKey: TilingPreferences.key) }
            if oldValue.enabled != preferences.enabled { updateRunning() }
            else if running { scheduleReflow() }
            updateShortcuts()
            updateOverlays()
        }
    }
    var shortcutPreferences: TilingShortcutPreferences {
        didSet { if monitoring { shortcutPreferences.save(to: defaults) }; updateShortcuts() }
    }
    var running = false
    var status = "Choose a layout, then start automatic tiling or tile once."
    var windowChoices: [TiledWindowChoice] = []
    var setups: [TilingSetup] {
        didSet { if monitoring, let data = try? JSONEncoder().encode(setups) { defaults.set(data, forKey: TilingSetup.key) } }
    }
    var focusActive = false
    var cleanSpaceActive = false
    var tabViewVisible = false
    var activeAppPath: String?
    var activeAppName = "Current app"
    var undoAvailable = false
    var learnedSizes: [TilingLearnedSize] = []
    var canUndo: Bool { undoAvailable }
    var activeAppIsTiled: Bool { activeAppPath.map { !preferences.excludedApps.contains($0) } ?? false }
    var onChange: (() -> Void)?
    var onUndo: ((String) -> Void)?
    var onManualMovement: (() -> Void)?
    let arranger: WindowArranger
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let monitoring: Bool
    @ObservationIgnored private var toolsActive = false
    @ObservationIgnored private var updatingPreferences = false
    @ObservationIgnored private var assignments: [String: TilingAssignment] = [:]
    @ObservationIgnored private var spaceKeys: [String: String] = [:]
    @ObservationIgnored private var desks: [String: TilingAssignment] = [:]
    @ObservationIgnored private var currentWindows: [WindowArranger.Window] = []
    @ObservationIgnored private var floating: Set<WindowReference> = []
    @ObservationIgnored private var expectedFrames: [WindowReference: CGRect] = [:]
    @ObservationIgnored private var focusedReference: WindowReference?
    @ObservationIgnored private var previousReference: WindowReference?
    @ObservationIgnored private var focusOriginal: (WindowReference, CGRect)?
    @ObservationIgnored private var busy = false
    @ObservationIgnored private var reflowQueued = false
    @ObservationIgnored private var pendingLayouts = TilingReflowRequests()
    @ObservationIgnored private var checkingMembership = false
    @ObservationIgnored private var pendingMembershipCheck = false
    @ObservationIgnored private var membership = TilingMembershipTracker()
    @ObservationIgnored private var presentedStacks: [String: [[WindowReference]]] = [:]
    @ObservationIgnored private var contextToken = TilingCancellationToken()
    @ObservationIgnored private var observation: TilingObservation?
    @ObservationIgnored private var workspaceObservers: [NSObjectProtocol] = []
    @ObservationIgnored private var screenObservers: [NSObjectProtocol] = []
    @ObservationIgnored private var globalMouse: Any?
    @ObservationIgnored private var localMouse: Any?
    @ObservationIgnored private var pointerTimer: Timer?
    @ObservationIgnored private var pointerCapture = TilingPointerCapture()
    @ObservationIgnored private var dragSource: (reference: WindowReference, start: CGPoint, frame: CGRect, generation: UInt64)?
    @ObservationIgnored private var setupTimer: Timer?
    @ObservationIgnored private var setupGeneration = UUID()
    @ObservationIgnored private var applyingSetup = false
    @ObservationIgnored private var hiddenBySetup: Set<pid_t> = []
    @ObservationIgnored private var screenshotBindings = ScreenshotBinding.defaults
    @ObservationIgnored private var capturedSetups: [UUID: [WindowReference]] = [:]
    @ObservationIgnored private let shortcuts = TilingShortcutManager()
    @ObservationIgnored private var recordingShortcut = false
    @ObservationIgnored var overlays = TilingOverlays()

    init(arranger: WindowArranger? = nil, defaults: UserDefaults = .standard, monitoring: Bool = true) {
        let arranger = arranger ?? WindowArranger()
        self.arranger = arranger; self.defaults = defaults; self.monitoring = monitoring
        preferences = monitoring ? TilingPreferences.load(from: defaults) : TilingPreferences()
        shortcutPreferences = monitoring ? TilingShortcutPreferences.load(from: defaults) : TilingShortcutPreferences()
        setups = monitoring ? TilingSetup.load(from: defaults) : []
        preferences.noPeek = false
        if monitoring {
            // Learned application size limits contain no window identities.
            arranger.learnedMinimums = TilingMinimumCache.load(from: defaults)
        }
        publishLearnedSizes()
        if monitoring { synchronizeDesks() }
    }

    func settings(for displayID: String) -> TilingScreenSettings { (preferences.screens[spaceKeys[displayID] ?? displayID] ?? preferences.screens[displayID] ?? TilingScreenSettings()).validated }
    private func synchronizeDesks() {
        for (id, assignment) in assignments { if let key = spaceKeys[id] { desks[key] = assignment } }
        var next: [String: String] = [:]
        for screen in NSScreen.screens {
            let id = DisplayChoice.identifier(for: screen)
            let info = spaceInfo(displayUUID: id)
            let space = info.flatMap { $0.ids.indices.contains($0.currentIndex) ? $0.ids[$0.currentIndex] : nil }
            next[id] = id + "/" + (space.map(String.init) ?? "desktop") + (screen.frame.height > screen.frame.width ? "/portrait" : "/landscape")
        }
        spaceKeys = next
        assignments = next.compactMapValues { desks[$0] }
    }
    func updateSettings(_ value: TilingScreenSettings, for displayID: String) {
        guard !displayID.isEmpty else { return }
        var value = value.validated
        if let screen = DisplayChoice.screen(id: displayID) { value.capacity = min(value.capacity, TilingGeometry.maxCapacity(in: screen.visibleFrame, layout: value.layout)) }
        guard value != settings(for: displayID) else { return }
        invalidatePointerCapture()
        if applyingSetup { cancelInFlight() }
        cancelSetup()
        // A slider supplies its latest value continuously. Keep the current
        // atomic placement intact, then apply the newest value for this display.
        updatingPreferences = true
        preferences.screens[displayID] = value
        if let key = spaceKeys[displayID] { preferences.screens[key] = value }
        updatingPreferences = false
        if monitoring, let data = try? JSONEncoder().encode(preferences.validated) { defaults.set(data, forKey: TilingPreferences.key) }
        if let original = focusOriginal,
           currentWindows.first(where: { $0.reference == original.0 }).flatMap({ self.displayID(for: $0) }) == displayID {
            if running { discardFocus() } else { exitFocus() }
        }
        if running { tileNow(displayID: displayID) }
    }
    func windows(for displayID: String) -> [TiledWindowChoice] { windowChoices.filter { $0.displayID == displayID } }
    func setShortcut(_ shortcut: TilingShortcut?, for command: TilingCommand) {
        if let problem = shortcutPreferences.problem(for: shortcut, replacing: command, screenshotBindings: screenshotBindings) { status = problem; return }
        shortcutPreferences.set(shortcut, for: command, screenshotBindings: screenshotBindings)
    }
    func setToolsActive(_ enabled: Bool) {
        toolsActive = enabled
        if !enabled { cancelInFlight(); cancelSetup(); discardFocus(); preferences.noPeek = false }
        if enabled && workspaceObservers.isEmpty { installObservers() }
        if !enabled { removeObservers() }
        updateRunning()
        updateShortcuts()
    }
    func setEnabled(_ enabled: Bool) {
        guard !enabled || AXIsProcessTrusted() else { status = "Enable Device Control access before starting automatic tiling."; return }
        preferences.enabled = enabled
        if enabled && !toolsActive { status = "Start DeskWisp’s tools to enable automatic tiling. Tile now works once." }
    }
    func pause() { cancelInFlight(); preferences.enabled = false; cancelSetup(); discardFocus(); overlays.hideAll(); status = "Tiling paused. Your windows stay where they are."; onChange?() }
    func undo() {
        pause()
        let hidden = hiddenBySetup; hiddenBySetup.removeAll()
        for pid in hidden { NSRunningApplication(processIdentifier: pid)?.unhide() }
        Task { status = await arranger.undoForTiling(); undoAvailable = arranger.canUndo; expectedFrames.removeAll(); onUndo?(status); onChange?() }
    }
    private func invalidatePointerCapture() { pointerCapture.invalidate(); dragSource = nil }
    private func cancelInFlight() { contextToken.cancel(); contextToken = TilingCancellationToken(); pendingLayouts.cancel(); pendingMembershipCheck = false; invalidatePointerCapture() }

    private var stageManagerActive: Bool { UserDefaults(suiteName: "com.apple.WindowManager")?.bool(forKey: "GloballyEnabled") == true }
    private func updateRunning() {
        guard monitoring else { return }
        let shouldRun = toolsActive && preferences.enabled && AXIsProcessTrusted()
        guard shouldRun != running else { return }
        running = shouldRun
        if shouldRun {
            if workspaceObservers.isEmpty { installObservers() }
            status = stageManagerActive ? "Tiling is paused while Stage Manager is on." : "Automatic tiling is on. New and closed windows reflow on each display."
            if !stageManagerActive { tileNow() }
        } else {
            cancelInFlight()
            if !toolsActive { removeObservers() }
            shortcuts.stop(); overlays.hideAll(); cancelSetup()
            status = "Tiling paused. Your windows stay where they are."
        }
        updateShortcuts(); onChange?()
    }
    private func updateShortcuts() {
        guard monitoring else { return }
        guard toolsActive && preferences.keyboardEnabled && shortcutPreferences.enabled && !recordingShortcut else { shortcuts.stop(); return }
        let unavailable = shortcuts.start(bindings: shortcutPreferences.bindings, screenshotBindings: screenshotBindings) { [weak self] in self?.perform($0) }
        if !unavailable.isEmpty { status = "Some shortcuts are in use: " + unavailable.joined(separator: ", ") }
    }
    func setShortcutRecording(_ recording: Bool) { recordingShortcut = recording; updateShortcuts() }

    func refreshChoices() {
        guard monitoring, AXIsProcessTrusted(), !busy else { return }
        Task { await refreshSnapshot() }
    }
    private func refreshSnapshot() async {
        guard monitoring, AXIsProcessTrusted() else { return }
        let token = contextToken
        let windows = await arranger.scanForTiling()
        let focused = await arranger.focusedReferenceForTiling()
        guard !token.isCancelled else { return }
        guard !busy else { if running { pendingMembershipCheck = true }; return }
        currentWindows = windows
        updateActiveWindow(reference: focused); publishChoices()
        publishLearnedSizes()
        updateOverlays()
        // A focus refresh can discover a new document before AXWindowCreated
        // arrives. Record it and request the same real membership change here.
        if running && !applyingSetup && membership.needsReflow(membershipSnapshot(windows)) { tileNow() }
    }
    private func displayID(for window: WindowArranger.Window) -> String? {
        DisplayChoice.current().first { LayoutDetection.belongs(window.frame, to: $0.frame, allScreens: NSScreen.screens.map(\.frame)) }?.id
    }
    private func updateActiveWindow(reference: WindowReference?) {
        if let reference, currentWindows.contains(where: { $0.reference == reference }) {
            if reference != focusedReference {
                previousReference = focusedReference; focusedReference = reference
                if let focusOriginal, focusOriginal.0 != reference { exitFocus() }
            }
            recordPresentation(reference)
        }
        if let app = NSWorkspace.shared.frontmostApplication, app.processIdentifier != ProcessInfo.processInfo.processIdentifier {
            activeAppPath = app.bundleURL?.path; activeAppName = app.localizedName ?? "Current app"
        }
    }
    private func recordPresentation(_ reference: WindowReference) {
        guard let window = currentWindows.first(where: { $0.reference == reference }), let id = displayID(for: window) else { return }
        _ = assignments[id]?.activate(reference)
        if let previous = presentedStacks[id] { presentedStacks[id] = TilingStackPresentation.recording(reference, in: previous) }
    }
    private func membershipSnapshot(_ windows: [WindowArranger.Window]) -> TilingMembershipSnapshot {
        var snapshot = TilingMembershipSnapshot()
        for window in windows where !floating.contains(window.reference) && !preferences.excludedApps.contains(window.path) {
            if let display = displayID(for: window) { snapshot.windows[window.reference] = display }
        }
        snapshot.workAreas = Dictionary(uniqueKeysWithValues: DisplayChoice.current().map { ($0.id, $0.visibleFrame) })
        return snapshot
    }
    private func checkWindowMembership() {
        guard toolsActive, !applyingSetup else { return }
        guard !busy, !checkingMembership else { pendingMembershipCheck = true; return }
        checkingMembership = true
        let token = contextToken
        Task {
            defer {
                checkingMembership = false
                if pendingMembershipCheck { pendingMembershipCheck = false; checkWindowMembership() }
            }
            let windows = await arranger.scanForTiling()
            guard !token.isCancelled, toolsActive else { return }
            guard !busy else { pendingMembershipCheck = true; return }
            currentWindows = windows
            let changed = running && membership.needsReflow(membershipSnapshot(windows))
            publishChoices()
            if changed { tileNow() }
            observeWindows()
        }
    }
    private func publishChoices() {
        windowChoices = currentWindows.compactMap { window in
            guard let displayID = displayID(for: window) else { return nil }
            let tile = assignments[displayID]?.tile(for: window.reference)
            let name = URL(fileURLWithPath: window.path).deletingPathExtension().lastPathComponent
            return TiledWindowChoice(id: window.reference, name: name, path: window.path, displayID: displayID,
                                     tile: tile, stackCount: tile.flatMap { assignments[displayID]?.stacks[$0].count } ?? 0,
                                     isFloating: floating.contains(window.reference) || preferences.excludedApps.contains(window.path) || tile == nil)
        }.sorted { ($0.displayID, $0.tile ?? 99, $0.name, $0.id.id) < ($1.displayID, $1.tile ?? 99, $1.name, $1.id.id) }
        let stackSnapshot = assignments
        windowChoices.sort { first, second in
            func rank(_ choice: TiledWindowChoice) -> Int {
                guard let tile = choice.tile, let stacks = stackSnapshot[choice.displayID]?.stacks, stacks.indices.contains(tile) else { return 0 }
                let stack = stacks[tile]
                return stack.firstIndex(of: choice.id) ?? 0
            }
            return (first.displayID, first.tile ?? 99, rank(first), first.id.id) < (second.displayID, second.tile ?? 99, rank(second), second.id.id)
        }
        undoAvailable = arranger.canUndo
        onChange?()
    }

    func tileNow(displayID: String? = nil) {
        guard monitoring, AXIsProcessTrusted() else { status = "Enable Device Control access before arranging windows."; return }
        guard !stageManagerActive else { status = "Tiling is paused while Stage Manager is on."; overlays.hideAll(); return }
        guard !busy else {
            pendingLayouts.enqueue(displayID: displayID); return
        }
        busy = true
        status = "Arranging visible windows…"
        let token = contextToken
        Task { await reflow(displayID: displayID, token: token) }
    }
    private func reflow(displayID: String?, token: TilingCancellationToken) async {
        defer {
            busy = false; publishChoices(); updateOverlays()
            if !applyingSetup, let request = pendingLayouts.take() { tileNow(displayID: request.displayID) }
            if pendingMembershipCheck { pendingMembershipCheck = false; checkWindowMembership() }
        }
        guard !token.isCancelled else { return }
        currentWindows = await arranger.scanForTiling()
        let focused = await arranger.focusedReferenceForTiling()
        guard !token.isCancelled else { return }
        updateActiveWindow(reference: focused)
        floating.formIntersection(currentWindows.map(\.reference))
        let reconciledWindows = currentWindows
        var processedDisplays: Set<String> = []
        var messages: [String] = []
        for screen in NSScreen.screens {
            let id = DisplayChoice.identifier(for: screen)
            guard displayID == nil || displayID == id else { continue }
            processedDisplays.insert(id)
            let settings = settings(for: id)
            let capacity = min(settings.capacity, TilingGeometry.maxCapacity(in: screen.visibleFrame, layout: settings.layout))
            var assignment = assignments[id] ?? TilingAssignment()
            let eligible = currentWindows.filter { window in
                self.displayID(for: window) == id && !preferences.excludedApps.contains(window.path) && !floating.contains(window.reference)
            }
            // Stable existing identities first; CGWindow order only seeds a new desk.
            let ordered = eligible.sorted { $0.id < $1.id }
            var transientRetryAvailable = true
            var minimumRefits = 0
            // Allow n removals, 2n new axis limits, one transient retry and the
            // final success. Feasible limits refit the same slots before floating.
            for _ in 0..<(max(1, ordered.count) * 3 + 2) {
                assignment.reconcile(ordered.map(\.reference).filter { !floating.contains($0) }, capacity: capacity, active: focusedReference, stackOverflow: preferences.stackOverflow)
                var frames = fittedFrames(assignment: assignment, windows: eligible, screen: screen, settings: settings)
                for _ in 0..<max(1, capacity) {
                    let invalid = assignment.stacks.enumerated().flatMap { tile, stack -> [WindowReference] in
                        guard frames.indices.contains(tile) else { return stack }
                        return stack.filter { reference in
                            guard let window = eligible.first(where: { $0.reference == reference }) else { return true }
                            let minimum = arranger.minimumSize(for: window)
                            return frames[tile].width + 4 < minimum.width || frames[tile].height + 4 < minimum.height
                        }
                    }
                    if invalid.isEmpty { break }
                    floating.formUnion(invalid)
                    assignment.reconcile(ordered.map(\.reference).filter { !floating.contains($0) }, capacity: capacity, active: focusedReference, stackOverflow: preferences.stackOverflow)
                    frames = fittedFrames(assignment: assignment, windows: eligible, screen: screen, settings: settings)
                    messages.append("An app needs more room and is floating.")
                }
                var placements = assignment.stacks.enumerated().flatMap { tile, stack -> [WindowArranger.Placement] in
                    guard frames.indices.contains(tile) else { return [] }
                    return stack.compactMap { reference in eligible.first(where: { $0.reference == reference }).map { .init(window: $0, frame: frames[tile]) } }
                }
                if let focusOriginal, let placement = placements.firstIndex(where: { $0.window.reference == focusOriginal.0 }) {
                    placements[placement] = .init(window: placements[placement].window, frame: TilingGeometry.workArea(in: screen.visibleFrame, settings: settings).insetBy(dx: settings.gap, dy: settings.gap))
                }
                let previousMinimums = arranger.learnedMinimums
                let result = await arranger.placeForTiling(placements, token: token)
                guard !token.isCancelled else { return }
                if result.succeeded {
                    assignments[id] = assignment
                    rememberPlacedFrames(result, placements: placements)
                    // Ordinary document windows retain native focus. Only a
                    // newly showing stack member needs to come above its peers.
                    let fronts = TilingStackPresentation.frontsToRaise(previous: presentedStacks[id] ?? [], next: assignment.stacks)
                    for reference in fronts where reference != focusedReference {
                        if let window = eligible.first(where: { $0.reference == reference }) { await arranger.raiseForTiling(window, activate: false, token: token) }
                    }
                    if let focusedReference, fronts.contains(focusedReference), let window = eligible.first(where: { $0.reference == focusedReference }) { await arranger.raiseForTiling(window, activate: false, token: token) }
                    guard !token.isCancelled else { return }
                    presentedStacks[id] = assignment.stacks
                    break
                } else {
                    // A failed transaction may also fail to confirm every
                    // rollback. Discard its old geometry baselines so a late
                    // native response cannot be mistaken for a manual move.
                    // A successful pass establishes fresh verified frames.
                    for placement in placements { expectedFrames.removeValue(forKey: placement.window.reference) }
                    if self.settings(for: id) != settings {
                        pendingLayouts.enqueue(displayID: id)
                        break
                    }
                    let learnedNewLimit = result.refused.contains { reference in
                        guard let window = eligible.first(where: { $0.reference == reference }) else { return false }
                        return TilingMinimumLearning.increased(arranger.minimumSize(for: window), from: previousMinimums[window.path] ?? CGSize(width: 100, height: 80))
                    }
                    if learnedNewLimit, minimumRefits < max(1, ordered.count) * 2 {
                        let minimums = minimumSizes(for: assignment, windows: eligible)
                        if let fitted = TilingGeometry.fittedFrames(in: screen.visibleFrame, settings: settings, minimums: minimums),
                           zip(fitted, frames).contains(where: { !WindowArranger.nearlyEqual($0, $1) }) {
                            minimumRefits += 1
                            continue
                        }
                    }
                    if result.retryable && transientRetryAvailable {
                        transientRetryAvailable = false
                        // A native resize can still overwrite accepted AX
                        // writes after the first settlement deadline. Give
                        // only this failed transaction time to finish before
                        // the single retry; ordinary input and successful
                        // placements never wait here.
                        try? await Task.sleep(nanoseconds: 350_000_000)
                        guard !token.isCancelled else { return }
                        if self.settings(for: id) != settings {
                            pendingLayouts.enqueue(displayID: id)
                            break
                        }
                        continue
                    }
                    let newlyRefused = result.refused.filter { !floating.contains($0) }
                    if newlyRefused.isEmpty {
                        // Placement rolled back without proving a constraint.
                        // Keep the last committed tile/stack membership too.
                        messages.append(result.message)
                        break
                    }
                    floating.formUnion(newlyRefused)
                    assignment.reconcile(ordered.map(\.reference).filter { !floating.contains($0) }, capacity: capacity, active: focusedReference, stackOverflow: preferences.stackOverflow)
                    assignments[id] = assignment
                    messages.append(result.message)
                }
            }
        }
        membership.commit(membershipSnapshot(reconciledWindows), displays: processedDisplays)
        currentWindows = await arranger.scanForTiling()
        guard !token.isCancelled else { return }
        // This pass only arranged the windows it started with. A document
        // opened during an awaited placement still needs the following pass.
        if membership.needsReflow(membershipSnapshot(currentWindows)) { pendingMembershipCheck = true }
        if monitoring { TilingMinimumCache.save(arranger.learnedMinimums, to: defaults) }
        publishLearnedSizes()
        status = messages.isEmpty ? (running ? "Automatic tiling is on. Each display keeps its own layout." : "Windows tiled. Undo restores their previous positions.") : Array(Set(messages)).sorted().joined(separator: " ")
        if running { observeWindows() }
    }

    private func rememberPlacedFrames(_ result: WindowArranger.PlacementResult, placements: [WindowArranger.Placement]) {
        for placement in placements { expectedFrames[placement.window.reference] = result.placedFrames[placement.window.reference] }
        let references = Set(placements.map { $0.window.reference })
        currentWindows = currentWindows.map { window in
            guard references.contains(window.reference), let actual = result.placedFrames[window.reference] else { return window }
            return WindowArranger.Window(element: window.element, id: window.id, pid: window.pid, path: window.path, frame: actual)
        }
    }
    private func minimumSizes(for assignment: TilingAssignment, windows: [WindowArranger.Window]) -> [CGSize] {
        assignment.stacks.map { stack in
            stack.compactMap { reference in windows.first(where: { $0.reference == reference }).map { arranger.minimumSize(for: $0) } }
                .reduce(CGSize.zero) { CGSize(width: max($0.width, $1.width), height: max($0.height, $1.height)) }
        }
    }
    private func fittedFrames(assignment: TilingAssignment, windows: [WindowArranger.Window], screen: NSScreen, settings: TilingScreenSettings) -> [CGRect] {
        let minimums = minimumSizes(for: assignment, windows: windows)
        if let fitted = TilingGeometry.fittedFrames(in: screen.visibleFrame, settings: settings, minimums: minimums) { return fitted }
        let original = TilingGeometry.frames(in: screen.visibleFrame, settings: settings, count: assignment.stacks.count)
        func fits(_ frames: [CGRect]) -> Bool {
            assignment.stacks.enumerated().allSatisfy { index, stack in
                frames.indices.contains(index) && stack.allSatisfy { reference in
                    guard let window = windows.first(where: { $0.reference == reference }) else { return false }
                    let minimum = arranger.minimumSize(for: window)
                    return frames[index].width + 4 >= minimum.width && frames[index].height + 4 >= minimum.height
                }
            }
        }
        if fits(original) { return original }
        // Move shared split lines just enough, keeping tile order intact.
        for share in stride(from: 0.3, through: 0.75, by: 0.025).sorted(by: { abs($0 - settings.mainShare) < abs($1 - settings.mainShare) }) {
            var candidate = settings; candidate.mainShare = share
            let frames = TilingGeometry.frames(in: screen.visibleFrame, settings: candidate, count: assignment.stacks.count)
            if fits(frames) { return frames }
        }
        return original
    }

    func toggleApp(path: String) {
        cancelInFlight(); cancelSetup()
        if preferences.excludedApps.contains(path) { preferences.excludedApps.removeAll { $0 == path } }
        else { preferences.excludedApps.append(path) }
        exitFocus()
        if running { tileNow() } else { refreshChoices() }
    }
    func floatWindow(reference: WindowReference) {
        cancelInFlight(); cancelSetup()
        discardFocus()
        if floating.contains(reference) { floating.remove(reference); tileNow(); return }
        floating.insert(reference)
        guard let window = currentWindows.first(where: { $0.reference == reference }), let id = displayID(for: window), let screen = DisplayChoice.screen(id: id) else { return }
        let target = floatingFrame(window, in: screen.visibleFrame)
        let token = contextToken
        Task {
            let result = await arranger.placeForTiling([.init(window: window, frame: target)], token: token)
            guard !token.isCancelled else { return }
            if result.succeeded { rememberPlacedFrames(result, placements: [.init(window: window, frame: target)]); tileNow() } else { status = result.message }
        }
    }
    private func floatingFrame(_ window: WindowArranger.Window, in area: CGRect) -> CGRect {
        let minimum = arranger.minimumSize(for: window)
        let width = min(area.width, max(minimum.width, min(window.frame.width, area.width * 0.72)))
        let height = min(area.height, max(minimum.height, min(window.frame.height, area.height * 0.78)))
        return CGRect(x: area.midX - width / 2, y: area.midY - height / 2, width: width, height: height)
    }
    func focusWindow(reference: WindowReference) {
        guard let window = currentWindows.first(where: { $0.reference == reference }) else { return }
        recordPresentation(reference)
        if focusOriginal?.0 != reference { exitFocus() }
        let token = contextToken
        Task { await arranger.raiseForTiling(window, token: token) }; previousReference = focusedReference; focusedReference = reference
        publishChoices(); updateOverlays()
    }
    func cycleStack(tile: Int, displayID: String, forward: Bool = true) {
        guard let reference = assignments[displayID]?.cycle(tile: tile, forward: forward) else { return }
        focusWindow(reference: reference)
    }
    func promote(reference: WindowReference) {
        cancelInFlight(); cancelSetup()
        guard let window = currentWindows.first(where: { $0.reference == reference }), let id = displayID(for: window), assignments[id]?.promoteToMain(reference) == true else { return }
        exitFocus(); tileNow(displayID: id); focusWindow(reference: reference)
    }
    func moveToNextDisplay(reference: WindowReference? = nil) {
        let reference = reference ?? focusedReference
        guard let window = currentWindows.first(where: { $0.reference == reference }), let id = displayID(for: window), let index = NSScreen.screens.firstIndex(where: { DisplayChoice.identifier(for: $0) == id }), NSScreen.screens.count > 1 else { status = "Connect another display to move a window there."; return }
        move(window, to: NSScreen.screens[(index + 1) % NSScreen.screens.count])
    }
    private func move(_ window: WindowArranger.Window, to screen: NSScreen) {
        cancelInFlight(); cancelSetup(); discardFocus()
        let id = DisplayChoice.identifier(for: screen)
        let sourceID = displayID(for: window)
        guard sourceID != id else { return }
        let settings = settings(for: id)
        var destination = assignments[id] ?? TilingAssignment()
        let existing = currentWindows.filter { self.displayID(for: $0) == id && !floating.contains($0.reference) && !preferences.excludedApps.contains($0.path) }
        let capacity = min(settings.capacity, TilingGeometry.maxCapacity(in: screen.visibleFrame, layout: settings.layout))
        destination.reconcile(existing.map(\.reference), capacity: capacity, active: nil, stackOverflow: preferences.stackOverflow)
        let full = destination.stacks.count >= capacity
        let tile = max(0, full ? destination.stacks.count - 1 : destination.stacks.count)
        let frames = TilingGeometry.frames(in: screen.visibleFrame, settings: settings, count: full ? capacity : destination.stacks.count + 1)
        guard frames.indices.contains(tile) else { return }
        var placements = [WindowArranger.Placement(window: window, frame: frames[tile])]
        var source = sourceID.flatMap { assignments[$0] }
        if full && preferences.crossDisplayOverflow == .swap, let front = destination.stacks[tile].first,
           let other = currentWindows.first(where: { $0.reference == front }) {
            var destinationStacks = destination.stacks; destinationStacks[tile][0] = window.reference
            destination.restore(stacks: destinationStacks)
            if let sourceTile = source?.tile(for: window.reference), var sourceStacks = source?.stacks,
               let index = sourceStacks[sourceTile].firstIndex(of: window.reference) {
                sourceStacks[sourceTile][index] = other.reference; source?.restore(stacks: sourceStacks)
            }
            placements.append(.init(window: other, frame: window.frame))
        } else {
            var stacks = destination.stacks
            if full { stacks[tile].insert(window.reference, at: 0) } else { stacks.append([window.reference]) }
            destination.restore(stacks: stacks)
        }
        let token = contextToken
        Task {
            let result = await arranger.placeForTiling(placements, token: token)
            guard !token.isCancelled else { return }
            if result.succeeded {
                assignments[id] = destination
                if let sourceID, let source { assignments[sourceID] = source }
                rememberPlacedFrames(result, placements: placements)
                for placement in placements { floating.remove(placement.window.reference) }
                tileNow(); focusWindow(reference: window.reference)
            } else { status = result.message }
        }
    }
    func closeWindow(reference: WindowReference) {
        guard let window = currentWindows.first(where: { $0.reference == reference }) else { return }
        let token = contextToken
        Task {
            let closed = await arranger.closeForTiling(window, token: token)
            if !closed && !token.isCancelled { status = "This app could not close that window. Use its normal Close command." }
        }
    }
    func toggleFocus() {
        if focusActive { exitFocus(); updateOverlays(); return }
        let token = contextToken
        Task { await refreshSnapshot(); guard !token.isCancelled else { return }; await enterFocus(token: token) }
    }
    private func enterFocus(token: TilingCancellationToken) async {
        guard !token.isCancelled else { return }
        guard let reference = focusedReference, let window = currentWindows.first(where: { $0.reference == reference }), let id = displayID(for: window), let screen = DisplayChoice.screen(id: id) else { status = "Activate a regular app window to focus it."; return }
        focusOriginal = (reference, window.frame)
        let settings = settings(for: id)
        let target = TilingGeometry.workArea(in: screen.visibleFrame, settings: settings).insetBy(dx: settings.gap, dy: settings.gap)
        let result = await arranger.placeForTiling([.init(window: window, frame: target)], captureUndo: false, token: token)
        guard !token.isCancelled else { return }
        guard result.succeeded else { focusOriginal = nil; status = result.message; return }
        rememberPlacedFrames(result, placements: [.init(window: window, frame: target)]); focusActive = true; await arranger.raiseForTiling(window, token: token)
        await refreshSnapshot(); updateOverlays()
    }
    func exitFocus() {
        if let original = focusOriginal {
            let token = contextToken
            expectedFrames.removeValue(forKey: original.0)
            Task {
                let visible = await arranger.scanForTiling()
                guard !token.isCancelled, let window = visible.first(where: { $0.reference == original.0 }) else { return }
                let result = await arranger.placeForTiling([.init(window: window, frame: original.1)], captureUndo: false, token: token)
                guard !token.isCancelled else { return }
                if result.succeeded { rememberPlacedFrames(result, placements: [.init(window: window, frame: original.1)]) }
                else { status = result.message }
            }
        }
        discardFocus()
    }
    private func discardFocus() {
        focusOriginal = nil; focusActive = false; cleanSpaceActive = false; overlays.hideCleanSpace()
    }
    func toggleNoPeek() {
        if preferences.noPeek { preferences.noPeek = false; updateOverlays(); return }
        let token = contextToken
        Task {
            await refreshSnapshot()
            guard !token.isCancelled else { return }
            preferences.noPeek = true; updateOverlays()
        }
    }
    func cleanSpace() {
        if cleanSpaceActive { exitFocus(); updateOverlays(); return }
        let token = contextToken
        Task {
            if !focusActive { await refreshSnapshot(); guard !token.isCancelled else { return }; await enterFocus(token: token) }
            guard focusActive, !token.isCancelled else { return }
            cleanSpaceActive = true; updateOverlays()
        }
    }
    func showTabView() {
        let token = contextToken
        Task { await refreshSnapshot(); guard !token.isCancelled else { return }; presentTabView() }
    }
    private func presentTabView() {
        guard !currentWindows.isEmpty else { status = "No visible windows to switch to."; return }
        tabViewVisible = true
        overlays.showTabView(windows: windowChoices, selected: previousReference ?? focusedReference, select: { [weak self] reference in
            self?.tabViewVisible = false; self?.overlays.hideTabView(); self?.focusWindow(reference: reference)
        }, cancel: { [weak self] in self?.tabViewVisible = false; self?.overlays.hideTabView() })
    }
    func updateOverlays() {
        guard monitoring, !stageManagerActive, toolsActive || focusActive || preferences.noPeek || cleanSpaceActive else { overlays.hideAll(); return }
        var appearance = preferences
        if !running { appearance.highlight = .none; appearance.quickActions = false }
        overlays.update(windows: currentWindows, assignments: assignments, focused: focusedReference, preferences: appearance, cleanSpace: cleanSpaceActive, controller: self)
    }

    private func scheduleReflow() {
        switch TilingReflowScheduling.forced(running: running, applyingSetup: applyingSetup, busy: busy, alreadyQueued: reflowQueued) {
        case .ignore: return
        case .afterCurrentPass:
            // Space/display changes cancel the old token while its worker may
            // still be finishing. Preserve a global pass for the new context.
            pendingLayouts.enqueue(displayID: nil); return
        case .dispatch: break
        }
        reflowQueued = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }; self.reflowQueued = false
            guard self.running else { return }
            if self.stageManagerActive { self.status = "Tiling is paused while Stage Manager is on."; self.overlays.hideAll(); return }
            self.tileNow()
        }
    }

    func perform(_ command: TilingCommand) {
        if command == .toggleTiling { setEnabled(!preferences.enabled); return }
        if command == .tabView { if tabViewVisible { overlays.advanceTabView() } else { showTabView() }; return }
        if command == .noPeek { toggleNoPeek(); return }
        let token = contextToken
        Task { await refreshSnapshot(); guard !token.isCancelled else { return }; performCurrent(command) }
    }
    private func performCurrent(_ command: TilingCommand) {
        switch command {
        case .retile: exitFocus(); tileNow()
        case .focus: toggleFocus()
        case .cleanSpace: cleanSpace()
        case .primary: if let reference = focusedReference { promote(reference: reference) }
        case .toggleFloat: if let reference = focusedReference { floatWindow(reference: reference) }
        case .alwaysFloat: if let path = activeAppPath { toggleApp(path: path) }
        case .nextStack, .previousStack:
            if let reference = focusedReference, let window = currentWindows.first(where: { $0.reference == reference }), let id = displayID(for: window), let tile = assignments[id]?.tile(for: reference) { cycleStack(tile: tile, displayID: id, forward: command == .nextStack) }
        case .nextWindow, .previousWindow:
            let ordered = DisplayChoice.current().flatMap { assignments[$0.id]?.visible ?? [] }
            if !ordered.isEmpty {
                let index = focusedReference.flatMap { ordered.firstIndex(of: $0) } ?? 0
                focusWindow(reference: ordered[(index + (command == .nextWindow ? 1 : ordered.count - 1)) % ordered.count])
            }
        case .swapLeft, .swapRight, .swapUp, .swapDown:
            swap(direction: command == .swapLeft ? .left : command == .swapRight ? .right : command == .swapUp ? .up : .down)
        case .grow, .shrink, .resetSize:
            if let window = currentWindows.first(where: { $0.reference == focusedReference }), let id = displayID(for: window) {
                var value = settings(for: id); value.mainShare = command == .resetSize ? 0.5 : min(0.75, max(0.3, value.mainShare + ((command == .grow) == (assignments[id]?.tile(for: window.reference) == 0) ? 0.05 : -0.05)))
                updateSettings(value, for: id); if !running { tileNow(displayID: id) }
            }
        case .capacity1, .capacity2, .capacity3, .capacity4, .capacity5:
            if let screen = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) }) ?? NSScreen.main {
                let id = DisplayChoice.identifier(for: screen)
                var value = settings(for: id)
                value.capacity = command == .capacity1 ? 1 : command == .capacity2 ? 2 : command == .capacity3 ? 3 : command == .capacity4 ? 4 : 5
                exitFocus(); updateSettings(value, for: id); if !running { tileNow(displayID: id) }
            }
        default: break
        }
    }
    private func swap(direction: TilingDirection) {
        guard let reference = focusedReference, let window = currentWindows.first(where: { $0.reference == reference }), let id = displayID(for: window), let screen = DisplayChoice.screen(id: id), let assignment = assignments[id], let tile = assignment.tile(for: reference) else { return }
        let frames = TilingGeometry.frames(in: screen.visibleFrame, settings: settings(for: id), count: assignment.stacks.count)
        if let destination = TilingGeometry.neighbor(of: tile, direction: direction, frames: frames) {
            _ = assignments[id]?.swap(reference, withTile: destination); exitFocus(); tileNow(displayID: id); focusWindow(reference: reference)
        } else {
            let other = NSScreen.screens.filter { $0 != screen }.filter { candidate in
                switch direction {
                case .left: candidate.frame.midX < screen.frame.midX
                case .right: candidate.frame.midX > screen.frame.midX
                case .up: candidate.frame.midY > screen.frame.midY
                case .down: candidate.frame.midY < screen.frame.midY
                }
            }.min { hypot($0.frame.midX - screen.frame.midX, $0.frame.midY - screen.frame.midY) < hypot($1.frame.midX - screen.frame.midX, $1.frame.midY - screen.frame.midY) }
            if let other { move(window, to: other) }
        }
    }
}

extension TilingController {
    private func publishLearnedSizes() {
        learnedSizes = arranger.learnedMinimums.filter { $0.value.width > 100 || $0.value.height > 80 }.map { path, size in
            TilingLearnedSize(path: path, name: URL(fileURLWithPath: path).deletingPathExtension().lastPathComponent, size: size)
        }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
    func forgetMinimums(path: String? = nil) {
        if let path { arranger.learnedMinimums.removeValue(forKey: path) } else { arranger.learnedMinimums.removeAll() }
        if monitoring { TilingMinimumCache.save(arranger.learnedMinimums, to: defaults) }
        publishLearnedSizes(); status = "Size limits forgotten. Choose Retile to learn them again."
    }
    func setScreenshotBindings(_ bindings: [ScreenshotBinding]) { screenshotBindings = bindings; updateShortcuts() }

    private func installObservers() {
        removeObservers()
        let workspace = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification,
                     NSWorkspace.didUnhideApplicationNotification, NSWorkspace.didHideApplicationNotification,
                     NSWorkspace.activeSpaceDidChangeNotification, NSWorkspace.didWakeNotification] {
            workspaceObservers.append(workspace.addObserver(forName: name, object: nil, queue: .main) { [weak self] notification in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    if notification.name == NSWorkspace.activeSpaceDidChangeNotification {
                        self.cancelInFlight(); self.cancelSetup(); self.discardFocus(); self.synchronizeDesks(); self.expectedFrames.removeAll()
                        self.overlays.hideAll(); self.onManualMovement?()
                        self.observeWindows(); self.scheduleReflow(); return
                    }
                    if notification.name == NSWorkspace.didWakeNotification {
                        self.synchronizeDesks(); self.observeWindows(); self.scheduleReflow(); return
                    }
                    self.observeWindows(); self.checkWindowMembership()
                }
            })
        }
        workspaceObservers.append(workspace.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, !self.busy else { return }
                Task {
                    await self.refreshSnapshot()
                    self.publishChoices(); self.updateOverlays()
                }
            }
        })
        workspaceObservers.append(workspace.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.cancelInFlight(); self?.cancelSetup(); self?.discardFocus(); self?.overlays.hideAll() }
        })
        screenObservers.append(NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }; self.cancelInFlight(); self.cancelSetup(); self.discardFocus(); self.overlays.hideAll()
                let ids = Set(DisplayChoice.current().map(\.id))
                self.assignments = self.assignments.filter { ids.contains($0.key) }
                self.synchronizeDesks()
                self.scheduleReflow()
            }
        })
        let mouseMask: NSEvent.EventTypeMask = [.leftMouseDown, .leftMouseUp, .leftMouseDragged, .mouseMoved, .flagsChanged]
        globalMouse = NSEvent.addGlobalMonitorForEvents(matching: mouseMask) { [weak self] event in self?.handlePointer(event, ownInterface: false) }
        localMouse = NSEvent.addLocalMonitorForEvents(matching: mouseMask) { [weak self] event in self?.handlePointer(event, ownInterface: true); return event }
        observeWindows()
    }

    private func removeObservers() {
        for observer in workspaceObservers { NSWorkspace.shared.notificationCenter.removeObserver(observer) }; workspaceObservers.removeAll()
        for observer in screenObservers { NotificationCenter.default.removeObserver(observer) }; screenObservers.removeAll()
        observation?.stop(); observation = nil
        if let globalMouse { NSEvent.removeMonitor(globalMouse) }; globalMouse = nil
        if let localMouse { NSEvent.removeMonitor(localMouse) }; localMouse = nil
        pointerTimer?.invalidate(); pointerTimer = nil; invalidatePointerCapture()
    }

    private func observeWindows() {
        guard toolsActive else { return }
        if observation == nil {
            observation = TilingObservation { [weak self] reference, notification in
                self?.windowEvent(reference, notification: notification)
            }
        }
        let apps = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular && $0.processIdentifier != ProcessInfo.processInfo.processIdentifier }
        observation?.update(applications: apps.map { TilingObservedApplication(pid: $0.processIdentifier, path: $0.bundleURL?.path ?? "") })
    }

    private func windowEvent(_ reference: WindowReference?, notification: String) {
        guard toolsActive else { return }
        if !running && notification != kAXFocusedWindowChangedNotification { checkWindowMembership(); return }
        if notification == kAXWindowCreatedNotification || notification == kAXUIElementDestroyedNotification {
            checkWindowMembership()
            return
        }
        guard !busy else { return }
        if notification == kAXFocusedWindowChangedNotification {
            if let reference, !currentWindows.contains(where: { $0.reference == reference }) { checkWindowMembership(); return }
            updateActiveWindow(reference: reference)
            publishChoices(); updateOverlays(); return
        }
        if notification == kAXMovedNotification || notification == kAXResizedNotification {
            guard NSEvent.pressedMouseButtons == 0 else { return }
            guard let reference, let expected = expectedFrames[reference], let window = currentWindows.first(where: { $0.reference == reference }) else { checkWindowMembership(); return }
            let token = contextToken
            Task {
                guard let actual = await arranger.frameForTiling(window), !token.isCancelled, running else { return }
                guard TilingWindowEventPolicy.acceptGeometryReply(captured: expected, current: expectedFrames[reference], busy: busy) else { return }
                if WindowArranger.nearlyEqual(actual, expected) { return }
                floating.insert(reference); expectedFrames.removeValue(forKey: reference)
                onManualMovement?(); cancelSetup(); discardFocus(); scheduleReflow()
            }
            return
        }
        checkWindowMembership()
    }

    private func handlePointer(_ event: NSEvent, ownInterface: Bool) {
        if event.type == .flagsChanged {
            if tabViewVisible && !event.modifierFlags.contains(.option) { tabViewVisible = false; overlays.finishTabView() }
            return
        }
        if ownInterface {
            pointerTimer?.invalidate()
            if event.type == .leftMouseDown { _ = pointerCapture.begin(ownInterface: true); dragSource = nil }
            else if event.type == .leftMouseUp { invalidatePointerCapture() }
            return
        }
        let point = NSEvent.mouseLocation
        if event.type == .leftMouseDown {
            pointerTimer?.invalidate()
            if overlays.quickActionsContain(point) { dragSource = nil; return }
            cancelInFlight()
            overlays.hideQuickActions()
            // Cancellation may still be restoring the old atomic pass. Let
            // this native gesture proceed without interpreting those frames.
            guard let generation = pointerCapture.begin(ownInterface: false, busy: busy) else { return }
            // Quartz's delivery-window field is a CGWindowID. NSEvent's
            // windowNumber belongs to AppKit and is not used as that identity.
            let delivered = event.cgEvent?.getIntegerValueField(.mouseEventWindowUnderMousePointerThatCanHandleThisEvent) ?? 0
            if delivered > 0 && delivered <= Int64(UInt32.max) {
                if let window = currentWindows.first(where: { $0.id == UInt32(delivered) }) {
                    dragSource = (window.reference, point, window.frame, generation)
                }
                return
            }
            let token = contextToken
            Task {
                let topmost = await arranger.topmostReferenceForTiling(at: point)
                guard !token.isCancelled, pointerCapture.accepts(generation, buttonDown: NSEvent.pressedMouseButtons & 1 != 0),
                      let window = currentWindows.first(where: { $0.reference == topmost }) else { return }
                dragSource = (window.reference, point, window.frame, generation)
            }
            return
        }
        if event.type == .leftMouseUp {
            let source = dragSource
            let validCapture = source.map { pointerCapture.isCurrent($0.generation) } ?? false
            invalidatePointerCapture()
            guard let source, validCapture, hypot(point.x - source.start.x, point.y - source.start.y) > 8,
                  let current = currentWindows.first(where: { $0.reference == source.reference }) else { return }
            let window = WindowArranger.Window(element: current.element, id: current.id, pid: current.pid, path: current.path, frame: source.frame)
            let token = contextToken
            let released = pointerCapture.generation
            Task {
                // Pointer travel alone is not a window drag (e.g. text selection).
                guard let actual = await arranger.frameForTiling(window), !token.isCancelled, pointerCapture.isCurrent(released),
                      !WindowArranger.nearlyEqual(actual, window.frame) else { return }
                let intent = (source.reference, source.start, event.modifierFlags.contains(.command), event.modifierFlags.contains(.option))
                finishWindowDrag(source: intent, window: window, point: point, actual: actual)
            }
            return
        }
        if event.type == .mouseMoved && NSEvent.pressedMouseButtons == 0 && (preferences.quickActions || preferences.focusFollowsMouse) {
            pointerTimer?.invalidate()
            pointerTimer = Timer.scheduledTimer(withTimeInterval: 0.18, repeats: false) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self, self.running, !self.stageManagerActive, NSEvent.pressedMouseButtons == 0 else { return }
                    let point = NSEvent.mouseLocation
                    if self.overlays.quickActionsContain(point) { return }
                    self.overlays.hideQuickActions()
                    let token = self.contextToken
                    let pointerGeneration = self.pointerCapture.generation
                    Task {
                        let topmost = await self.arranger.topmostReferenceForTiling(at: point)
                        guard !token.isCancelled, self.pointerCapture.isCurrent(pointerGeneration), self.running, !self.busy, NSEvent.pressedMouseButtons == 0,
                              hypot(NSEvent.mouseLocation.x - point.x, NSEvent.mouseLocation.y - point.y) <= 2,
                              let topmost, let window = self.currentWindows.first(where: { $0.reference == topmost }) else { return }
                        let fronts = Set(self.assignments.values.flatMap(\.visible))
                        guard fronts.contains(topmost) || topmost == self.focusedReference else { return }
                        if self.preferences.focusFollowsMouse && window.reference != self.focusedReference { self.focusWindow(reference: window.reference) }
                        if self.preferences.quickActions && point.y > window.frame.maxY - 38 { self.overlays.showQuickActions(window: window, controller: self) }
                    }
                }
            }
        }
    }
    private func finishWindowDrag(source: (WindowReference, CGPoint, Bool, Bool), window: WindowArranger.Window, point: CGPoint, actual: CGRect) {
        onManualMovement?(); cancelSetup(); discardFocus()
        guard running else { refreshChoices(); return }
        if source.2 {
            for (id, assignment) in assignments {
                guard let screen = DisplayChoice.screen(id: id) else { continue }
                let frames = TilingGeometry.frames(in: screen.visibleFrame, settings: settings(for: id), count: assignment.stacks.count)
                guard let tile = frames.firstIndex(where: { $0.contains(point) }) else { continue }
                if displayID(for: window) == id {
                    if source.3 { _ = assignments[id]?.stack(source.0, inTile: tile) }
                    else { _ = assignments[id]?.swap(source.0, withTile: tile) }
                    tileNow(displayID: id); focusWindow(reference: source.0)
                } else { move(window, to: screen) }
                return
            }
        }
        guard let originalID = displayID(for: window), let screen = DisplayChoice.screen(id: originalID) else { return }
        if LayoutDetection.belongs(actual, to: screen.frame, allScreens: NSScreen.screens.map(\.frame)) {
            // A native titlebar drag returns to its tile. Resizing the primary
            // shared split changes proportions; outside edges return to the grid.
            if assignments[originalID]?.tile(for: window.reference) == 0 {
                var value = settings(for: originalID)
                let area = TilingGeometry.workArea(in: screen.visibleFrame, settings: value).insetBy(dx: value.gap, dy: value.gap)
                let vertical = value.layout == .rows || screen.frame.height > screen.frame.width
                let changed = vertical ? abs(actual.height - window.frame.height) : abs(actual.width - window.frame.width)
                let count = assignments[originalID]?.stacks.count ?? 1
                if changed > 4 && count > 1 {
                    let divisions = value.layout == .columns || value.layout == .rows ? count : 2
                    let room = (vertical ? area.height : area.width) - value.gap * CGFloat(divisions - 1)
                    value.mainShare = min(0.75, max(0.25, (vertical ? actual.height : actual.width) / max(1, room)))
                    updateSettings(value, for: originalID)
                }
            }
            tileNow(displayID: originalID)
        } else {
            // A plain cross-screen drag joins only if that display has room.
            if let destination = NSScreen.screens.first(where: { LayoutDetection.belongs(actual, to: $0.frame, allScreens: NSScreen.screens.map(\.frame)) }) {
                let id = DisplayChoice.identifier(for: destination)
                let value = settings(for: id)
                let capacity = min(value.capacity, TilingGeometry.maxCapacity(in: destination.visibleFrame, layout: value.layout))
                if (assignments[id]?.stacks.count ?? 0) < capacity { tileNow(); return }
            }
            floating.insert(source.0); expectedFrames.removeValue(forKey: source.0)
            refreshChoices(); scheduleReflow()
        }
    }

}

extension TilingController {
    func saveSetup(name: String) {
        refreshChoices()
        let name = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(80))
        guard !name.isEmpty else { status = "Give this setup a name."; return }
        let snapshot = setupSnapshot()
        guard !snapshot.isEmpty else { status = "Tile your visible windows before saving a setup."; return }
        let setup = TilingSetup(name: name, displays: snapshot)
        setups.append(setup)
        capturedSetups[setup.id] = snapshot.flatMap { display in assignments[display.id]?.windows ?? [] }
        status = "\(name) saved with apps and layouts on \(snapshot.count) displays."
    }
    private func setupSnapshot() -> [TilingSetupDisplay] {
        DisplayChoice.current().compactMap { display in
            guard let assignment = assignments[display.id], !assignment.stacks.isEmpty else { return nil }
            let tiles = assignment.stacks.map { stack in stack.compactMap { reference in currentWindows.first { $0.reference == reference }?.path } }.filter { !$0.isEmpty }
            guard !tiles.isEmpty else { return nil }
            return TilingSetupDisplay(id: display.id, name: display.name, settings: settings(for: display.id), tiles: tiles)
        }
    }
    func updateSetup(id: UUID) {
        refreshChoices()
        guard let index = setups.firstIndex(where: { $0.id == id }) else { return }
        let snapshot = setupSnapshot()
        guard !snapshot.isEmpty else { status = "Tile your visible windows before updating this setup."; return }
        setups[index].displays = snapshot
        capturedSetups[id] = snapshot.flatMap { assignments[$0.id]?.windows ?? [] }
        status = "\(setups[index].name) updated from your current screens."
    }
    func renameSetup(id: UUID, name: String) {
        let name = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(80))
        guard !name.isEmpty, let index = setups.firstIndex(where: { $0.id == id }) else { return }
        setups[index].name = name
    }
    func deleteSetup(id: UUID) { setups.removeAll { $0.id == id }; capturedSetups.removeValue(forKey: id) }
    private func cancelSetup() { setupGeneration = UUID(); setupTimer?.invalidate(); setupTimer = nil; applyingSetup = false }

    func activateSetup(id: UUID) {
        guard let setup = setups.first(where: { $0.id == id }), AXIsProcessTrusted() else { status = "Enable Device Control access before opening a setup."; return }
        cancelInFlight(); cancelSetup(); discardFocus()
        let paths = Set(setup.displays.flatMap { $0.tiles.flatMap { $0 } })
        let runningPaths = Set(NSWorkspace.shared.runningApplications.compactMap { $0.bundleURL?.path })
        for path in paths.subtracting(runningPaths) {
            guard FileManager.default.fileExists(atPath: path) else { status = "\(URL(fileURLWithPath: path).deletingPathExtension().lastPathComponent) is no longer installed. Update this setup."; return }
        }
        applyingSetup = true
        for path in paths.subtracting(runningPaths) {
            let configuration = NSWorkspace.OpenConfiguration(); configuration.activates = false
            NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: path), configuration: configuration) { _, _ in }
        }
        for app in NSWorkspace.shared.runningApplications where app.bundleURL.map({ paths.contains($0.path) }) == true { app.unhide() }
        let generation = setupGeneration
        let deadline = ProcessInfo.processInfo.systemUptime + 12
        status = "Opening \(setup.name)… waiting for its visible windows."
        Task { [self] in
            guard setupGeneration == generation else { return }
            guard !(await tryApplySetup(setup, finalAttempt: false, generation: generation)) else {
                if setupGeneration == generation { applyingSetup = false }; return
            }
            guard setupGeneration == generation else { return }
            setupTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] timer in
            MainActor.assumeIsolated {
                guard let self, self.setupGeneration == generation else { timer.invalidate(); return }
                Task {
                    guard self.setupGeneration == generation else { return }
                    if await self.tryApplySetup(setup, finalAttempt: ProcessInfo.processInfo.systemUptime >= deadline, generation: generation) {
                        timer.invalidate()
                        if self.setupGeneration == generation { self.setupTimer = nil; self.applyingSetup = false }
                    }
                }
            }
        }
    }
    }
    // Resolve every app and connected display before moving or hiding anything.
    // A duplicate-app setup loaded after relaunch asks for a fresh capture.
    private func tryApplySetup(_ setup: TilingSetup, finalAttempt: Bool, generation: UUID) async -> Bool {
        guard setupGeneration == generation else { return true }
        guard !busy else { return false }
        busy = true
        defer { busy = false }
        let token = contextToken
        let windows = await arranger.scanForTiling()
        guard !token.isCancelled, setupGeneration == generation else { return true }
        let paths = setup.displays.flatMap { $0.tiles.flatMap { $0 } }
        let references: [WindowReference]
        do {
            references = try WindowSelection.resolve(paths.map(Optional.some), among: windows.map { .init(reference: $0.reference, path: $0.path) }, remembered: capturedSetups[setup.id])
        } catch let error as WindowSelection.Failure {
            if finalAttempt || !error.retryable { status = "\(setup.name): \(error.message)"; return true }
            return false
        } catch { status = "This setup’s windows could not be identified."; return true }
        guard setup.displays.allSatisfy({ DisplayChoice.screen(id: $0.id) != nil }) else {
            status = "A display in \(setup.name) is disconnected. Reconnect it or update the setup from your current screens."; return true
        }
        var placements: [WindowArranger.Placement] = []
        var nextAssignments: [String: TilingAssignment] = [:]
        var offset = 0
        for display in setup.displays {
            guard let screen = DisplayChoice.screen(id: display.id) else { return true }
            let frames = TilingGeometry.frames(in: screen.visibleFrame, settings: display.settings, count: display.tiles.count)
            guard frames.count == display.tiles.count else { status = "This setup no longer fits its display. Update it from your screens."; return true }
            let displayRefs = Array(references[offset..<(offset + display.tiles.flatMap { $0 }.count)])
            var stacks: [[WindowReference]] = []
            var displayOffset = 0
            for (tile, paths) in display.tiles.enumerated() {
                let stackRefs = Array(displayRefs[displayOffset..<(displayOffset + paths.count)])
                stacks.append(stackRefs)
                for reference in stackRefs {
                    guard let window = windows.first(where: { $0.reference == reference }) else { status = "A setup window closed. Try again."; return true }
                    placements.append(.init(window: window, frame: frames[tile]))
                }
                displayOffset += paths.count
            }
            nextAssignments[display.id] = TilingAssignment(stacks: stacks); offset += displayRefs.count
        }
        let result = await arranger.placeForTiling(placements, token: token)
        guard !token.isCancelled else { return true }
        guard result.succeeded else { status = "\(setup.name): \(result.message)"; return true }
        assignments = nextAssignments
        rememberPlacedFrames(result, placements: placements)
        for placement in placements { floating.remove(placement.window.reference) }
        updatingPreferences = true
        for display in setup.displays {
            preferences.screens[display.id] = display.settings
            if let key = spaceKeys[display.id] { preferences.screens[key] = display.settings }
        }
        updatingPreferences = false
        if let data = try? JSONEncoder().encode(preferences.validated) { defaults.set(data, forKey: TilingPreferences.key) }
        let included = Set(paths)
        for app in NSWorkspace.shared.runningApplications where app.activationPolicy == .regular && app.processIdentifier != ProcessInfo.processInfo.processIdentifier {
            if let path = app.bundleURL?.path, !included.contains(path), !app.isHidden { hiddenBySetup.insert(app.processIdentifier); app.hide() }
        }
        capturedSetups[setup.id] = references
        currentWindows = await arranger.scanForTiling(); publishChoices(); updateOverlays()
        status = "\(setup.name) is on screen. Other apps are hidden; none were quit. Undo restores window positions."
        return true
    }
}
