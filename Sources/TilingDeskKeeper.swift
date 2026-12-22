import Cocoa

// Keeps desks up to date and puts them back. Reading and moving windows happens
// on the tiling worker; none of this runs in the mouse, scroll or Spaces path.
extension TilingController {
    static func deskDisplays(_ displays: [DisplayChoice]) -> [TilingDeskDisplay] {
        displays.sorted { ($0.frame.minX, $0.id) < ($1.frame.minX, $1.id) }.map {
            TilingDeskDisplay(id: $0.id, name: $0.name, builtIn: $0.isBuiltIn, aspect: Double($0.visibleFrame.width / max(1, $0.visibleFrame.height)))
        }
    }
    var currentDeskID: String { TilingDesk.id(deskDisplays.map(\.id)) }
    var currentDesk: TilingDesk? { deskStore[currentDeskID] }
    var otherDesks: [TilingDesk] { deskStore.desks.filter { $0.id != currentDeskID }.sorted { $0.updated > $1.updated } }
    var currentDeskTitle: String { TilingDesk.title(of: deskDisplays, among: deskStore.desks) }
    func title(of desk: TilingDesk) -> String { TilingDesk.title(of: desk.displays, among: deskStore.desks) }

    func updateDesk(_ id: String, _ change: (inout TilingDesk) -> Void) {
        deskStore.update(id, change)
        if let desk = deskStore[id], !desk.restores, deskRestore?.desk.id == id { stopDeskRestore() }
        saveDesks()
    }
    func forgetDesk(_ id: String) {
        deskStore.desks.removeAll { $0.id == id }
        saveDesks()
        if id == currentDeskID { scheduleDeskSave() }
    }
    private func saveDesks() { if monitoring { deskStore.save(to: defaults) } }
    private var now: TimeInterval { ProcessInfo.processInfo.systemUptime }

    // MARK: Keeping up to date

    /// Waits for a quiet moment. A window that never stops moving is still saved.
    func scheduleDeskSave(after delay: TimeInterval = 1.5) {
        guard monitoring, toolsActive else { return }
        let requested = deskSaveRequested ?? now
        deskSaveRequested = requested
        deskSaveDue = min(now + delay, max(now, requested + 10))
        guard deskSaveTask == nil else { return }
        deskSaveTask = Task { [weak self] in
            var retries = 0
            while let due = self?.deskSaveDue {
                let wait = due - ProcessInfo.processInfo.systemUptime
                if wait > 0 { try? await Task.sleep(for: .seconds(wait)); continue }
                self?.deskSaveDue = nil; self?.deskSaveRequested = nil
                guard let self, await !self.saveCurrentDesk(), retries < 30 else { retries = 0; continue }
                retries += 1
                self.scheduleDeskSave(after: 2)
            }
            self?.deskSaveTask = nil
        }
    }

    /// Returns false when it should be tried again shortly.
    private func saveCurrentDesk() async -> Bool {
        // Focus enlarges one window for a while. That is not where it belongs.
        guard toolsActive, !asleep, AXIsProcessTrusted(), !stageManagerActive, focusOriginal == nil else { return true }
        // A dock connects its displays one by one, and macOS moves windows
        // around meanwhile. Neither is an arrangement anyone made.
        guard displayLayoutReady(), !busy, now >= displaysSettledAt + 10, NSEvent.pressedMouseButtons == 0 else { return false }
        guard let snapshot = await arranger.scanWorkspace() else { return false }
        guard !asleep, toolsActive, displayLayoutReady(), !busy, snapshot.catalog.displays == displayTransition.displays else { return false }

        let saved = currentDesk
        let existing = TilingWindowInventory.all() ?? []
        var visible: [TilingDesktopLocation: TilingDeskDesktop] = [:]
        for display in snapshot.catalog.displays {
            guard let live = snapshot.catalog.currentDesktop(for: display.id) else { continue }
            if let restore = deskRestore, let location = restore.saved(for: live, in: snapshot.catalog), restore.isUnfinished(location) { continue }
            let assignment = running ? assignments[display.id] : nil
            func order(_ reference: WindowReference) -> (Int, Int, UInt32) {
                guard let tile = assignment?.tile(for: reference) else { return (.max, 0, reference.id) }
                return (tile, assignment?.stacks[tile].firstIndex(of: reference) ?? 0, reference.id)
            }
            var windows = snapshot.windows.filter { snapshot.locationsByWindow[$0.reference]?.contains(live.location) == true }
                .sorted { order($0.reference) < order($1.reference) }
                .compactMap { window in
                    TilingDeskFrame(window.frame, in: display.visibleFrame).map {
                        TilingDeskWindow(path: window.path, frame: $0, tile: assignment?.tile(for: window.reference), reference: window.reference)
                    }
                }
            let before = saved?.desktop(at: live.location)?.windows ?? []
            // Nothing left on screen, yet the windows still exist: the screen is
            // locked or the desktop is showing. They have not been put away.
            if windows.isEmpty, before.contains(where: { $0.reference.map(existing.contains) == true }) { continue }
            windows += before.filter { snapshot.hiddenAppPaths.contains($0.path) }
            visible[live.location] = TilingDeskDesktop(id: live.id, ordinal: live.ordinal, tiled: assignment != nil, windows: windows)
        }
        let observation = TilingDeskObservation(displays: Self.deskDisplays(snapshot.catalog.displays),
            desktops: Dictionary(snapshot.catalog.desktops.map { ($0.location, $0.ordinal) }, uniquingKeysWith: { first, _ in first }), visible: visible)
        if deskStore.record(observation) { saveDesks() }
        return true
    }

    // MARK: Putting a desk back

    /// `quiet` is for waking up at the same desk, where usually nothing moved.
    func beginDeskRestore(quiet: Bool) {
        guard toolsActive, let desk = currentDesk, desk.restores, desk.windowCount > 0 else { return }
        deskPassFailures = 0
        deskRestore = TilingDeskRestore(desk: desk, quiet: quiet, now: now)
        if !quiet { status = "Putting your windows back…" }
        resumeDeskRestore()
    }
    func endDeskRestore() {
        deskRestoreTask?.cancel(); deskRestoreTask = nil
        deskRestore = nil
        if deskProgress != nil { deskProgress = nil }
    }
    /// The panel's “Stop and leave as is”.
    func stopDeskRestore() {
        guard deskRestore != nil else { return }
        cancelInFlight(); endDeskRestore()
        returningDesks.removeAll()
        status = "Stopped. Your windows stay where they are."
        publishChoices(); scheduleDeskSave()
    }
    /// A command on these windows means the person has moved on from the restore.
    func takeOverDesk() {
        guard let restore = deskRestore, let catalog = TilingDesktopCatalog.current() else { return }
        let visible = Array(visibleDesktops(in: catalog).keys)
        // A pass holds its own copy of the plan, so stop it before changing that.
        if visible.contains(where: restore.isUnfinished) { cancelInFlight() }
        deskRestore?.end(visible)
        publishDeskProgress(catalog)
    }

    /// Saved desktops on screen now, with the live desktop each one belongs to.
    private func visibleDesktops(in catalog: TilingDesktopCatalog) -> [TilingDesktopLocation: TilingDesktopDescriptor] {
        guard let deskRestore else { return [:] }
        return catalog.displays.reduce(into: [:]) { result, display in
            if let live = catalog.currentDesktop(for: display.id), let location = deskRestore.saved(for: live, in: catalog) { result[location] = live }
        }
    }
    /// True until the first look at a visible desktop, so tiling waits its turn.
    var deskPassIsWaiting: Bool {
        guard let deskRestore, !deskRestore.waiting.isEmpty, let catalog = TilingDesktopCatalog.current() else { return false }
        return visibleDesktops(in: catalog).keys.contains(where: deskRestore.isWaiting)
    }

    func resumeDeskRestore() {
        guard deskRestore != nil else { return }
        runDeskPass()
        guard deskRestoreTask == nil else { return }
        // Windows can come back late, so look again while a desktop settles.
        deskRestoreTask = Task { [weak self] in
            repeat {
                try? await Task.sleep(for: .seconds(1.5))
                guard !Task.isCancelled else { return }
            } while self?.checkDeskRestore() == true
            self?.deskRestoreTask = nil
        }
    }
    func continueDeskRestore() {
        guard let deskRestore, let catalog = TilingDesktopCatalog.current(),
              !deskRestore.due(Array(visibleDesktops(in: catalog).keys), windows: Set(currentWindows.map(\.reference)), now: now).isEmpty else { return }
        resumeDeskRestore()
    }
    /// Returns whether to look again in a moment.
    private func checkDeskRestore() -> Bool {
        guard deskRestore != nil else { return false }
        if deskRestore?.settle(now: now).isEmpty == false { finishSettledDesktops() }
        guard let restore = deskRestore else { return false }
        if restore.finished(now: now) { endDeskRestore(); return false }
        guard restore.settling || deskPassIsWaiting else { return false }
        runDeskPass()
        return true
    }
    private func finishSettledDesktops() {
        guard let restore = deskRestore else { return }
        scheduleDeskSave()
        guard !restore.quiet else { return }
        let total = restore.total
        guard total.total > 0 else { return }
        deskStore.update(restore.desk.id) { $0.lastRestored = TilingDeskRestored(date: Date(), placed: total.placed, total: total.total) }
        saveDesks()
    }

    func runDeskPass() {
        guard deskRestore != nil, !deskHeld, toolsActive, AXIsProcessTrusted(), !stageManagerActive, displayLayoutReady() else { return }
        // The next look follows by itself, or when the button is up.
        guard !busy, undoRequests == 0, NSEvent.pressedMouseButtons & 1 == 0 else { return }
        busy = true
        let token = contextToken
        Task {
            let outcome = await placeDueDesktops(token: token)
            if outcome == .unreadable {
                deskPassFailures += 1
                if deskPassFailures >= 5 { endDeskRestore(); status = "Your desktops could not be read, so windows stay where they are." }
                else { try? await Task.sleep(for: .milliseconds(400)) }
            } else { deskPassFailures = 0 }
            finishPass()
            if outcome == .placed { scheduleReflow(); scheduleDeskSave() }
        }
    }

    private enum DeskPass { case nothing, placed, interrupted, unreadable }

    private func placeDueDesktops(token: TilingCancellationToken) async -> DeskPass {
        guard let catalog = TilingDesktopCatalog.current() else { return .unreadable }
        let windows = await arranger.scanForTiling()
        guard !token.isCancelled, displayLayoutReady(), var restore = deskRestore else { return .interrupted }
        guard TilingDesktopCatalog.current() == catalog else { return .unreadable }
        currentWindows = windows
        let visible = visibleDesktops(in: catalog)
        let present = Set(windows.map(\.reference))
        let due = restore.due(Array(visible.keys), windows: present, now: now).sorted { ($0.displayID, $0.desktopID) < ($1.displayID, $1.desktopID) }
        guard !due.isEmpty else { publishDeskProgress(catalog); return .nothing }

        if restore.desk.opensApps { for location in due where restore.isWaiting(location) { openMissingApps(at: location, in: &restore) } }
        let areas = Dictionary(uniqueKeysWithValues: catalog.displays.map { ($0.id, $0.visibleFrame) })
        let slots = due.flatMap { location in
            restore.slots(for: location).map { TilingDeskMatching.Slot(location: location, window: $0, target: $0.frame.frame(in: areas[location.displayID] ?? .zero)) }
        }
        // Without a full list nothing can be called closed, so nothing stands in.
        let existing = TilingWindowInventory.all()
        let reserved = Set(restore.desk.displays.flatMap { $0.desktops.flatMap { $0.windows.compactMap(\.reference) } }).union(restore.released)
        let matches = TilingDeskMatching.match(slots, among: windows.map { .init(reference: $0.reference, path: $0.path, frame: $0.frame) },
                                               existing: existing ?? [], reserved: existing == nil ? reserved : reserved.intersection(existing ?? []),
                                               allowsReplacement: { existing != nil && restore.allowsReplacement(for: $0.window, at: $0.location) })
        var arranged = false
        for location in due {
            guard let live = visible[location], let desktop = restore.desk.desktop(at: location) else { continue }
            let first = restore.isWaiting(location)
            publishDeskProgress(catalog, placing: location)
            var here: [(slot: TilingDeskMatching.Slot, window: WindowArranger.Window)] = []
            for (index, slot) in slots.enumerated() where slot.location == location {
                if let reference = matches[index], let window = windows.first(where: { $0.reference == reference }) { here.append((slot, window)) }
            }
            // With tiling on, a tiled window only has to reach its display.
            func inPlace(_ item: (slot: TilingDeskMatching.Slot, window: WindowArranger.Window)) -> Bool {
                running && desktop.tiled && item.slot.window.tile != nil ? displayID(for: item.window) == location.displayID
                    : WindowArranger.nearlyEqual(item.window.frame, restore.accepted[item.window.reference] ?? item.slot.target)
            }
            let away = here.filter { !inPlace($0) }
            guard let outcome = await placeOnDesk(away.map { .init(window: $0.window, frame: $0.slot.target) }, in: areas[location.displayID] ?? .zero, token: token) else { return .interrupted }
            for reference in outcome.refused { restore.release(reference) }
            let placed = here.filter { inPlace($0) || outcome.placed[$0.window.reference] != nil }
            restore.accept(outcome.placed)
            if first || !outcome.placed.isEmpty { arranged = true; restoreMembership(placed, of: desktop, on: live, first: first) }
            let missing = Set(slots.filter { $0.location == location }.compactMap(\.window.reference)).subtracting(present).filter { existing?.contains($0) == true }
            restore.finishedPass(location, placed: placed.count, total: desktop.windows.count, missing: missing, now: now)
        }
        // Nothing above awaits without checking the token, so no release is lost.
        guard !token.isCancelled, deskRestore != nil else { return .interrupted }
        deskRestore = restore
        publishDeskProgress(catalog)
        if arranged, !restore.quiet {
            let total = restore.total
            status = total.placed == total.total ? "Your windows are back in place." : "\(total.placed) of \(total.total) windows are back. The others closed or are on another desktop."
        }
        return arranged ? .placed : .nothing
    }

    /// Places what it can. One app that refuses must not hold up the rest.
    /// Returns nil when the person or macOS interrupted it.
    private func placeOnDesk(_ wanted: [WindowArranger.Placement], in area: CGRect, token: TilingCancellationToken) async -> (placed: [WindowReference: CGRect], refused: Set<WindowReference>)? {
        var queue = [wanted], placed: [WindowReference: CGRect] = [:], refused = Set<WindowReference>()
        var enlarged = Set<WindowReference>(), retried = false
        while var batch = queue.popLast() {
            guard !batch.isEmpty else { continue }
            let result = await arranger.placeForTiling(batch, token: token)
            guard !token.isCancelled, displayLayoutReady() else { return nil }
            if result.succeeded {
                rememberPlacedFrames(result, placements: batch)
                for placement in batch { placed[placement.window.reference] = result.placedFrames[placement.window.reference] ?? placement.frame }
                continue
            }
            let failed = Set(result.refused)
            if !failed.isEmpty {
                batch = batch.compactMap { placement in
                    let reference = placement.window.reference
                    guard failed.contains(reference) else { return placement }
                    // An app may need more room than it was given last time.
                    let minimum = arranger.minimumSize(for: placement.window)
                    let frame = TilingDeskFrame.contained(placement.frame, minimum: minimum, in: area)
                    guard let frame, enlarged.insert(reference).inserted, !WindowArranger.nearlyEqual(frame, placement.frame) else { refused.insert(reference); return nil }
                    return .init(window: placement.window, frame: frame)
                }
                queue.append(batch); continue
            }
            if result.retryable, !retried {
                retried = true
                try? await Task.sleep(for: .milliseconds(350))
                guard !token.isCancelled else { return nil }
                queue.append(batch); continue
            }
            // Something in the batch closed or never settled. Try them singly.
            if batch.count > 1 { queue.append(contentsOf: batch.map { [$0] }) }
        }
        return (placed, refused)
    }

    /// Tiled windows return to the same tiles and stacks, floating ones float.
    private func restoreMembership(_ items: [(slot: TilingDeskMatching.Slot, window: WindowArranger.Window)], of desktop: TilingDeskDesktop, on live: TilingDesktopDescriptor, first: Bool) {
        guard desktop.tiled else { return }
        for item in items {
            if item.slot.window.tile == nil { stopManaging(item.window.reference) } else { admit(item.window) }
        }
        saveAdmission()
        guard first else { return }
        let tiled = items.filter { $0.slot.window.tile != nil }
        let stacks = Dictionary(grouping: tiled) { $0.slot.window.tile ?? 0 }.sorted { $0.key < $1.key }.map { $0.value.map(\.window.reference) }
        let key = deskKey(stableKey(live))
        let known = desks[key]?.windows ?? []
        if !stacks.isEmpty, !Set(tiled.map(\.window.reference)).isSubset(of: known) {
            desks[key] = TilingAssignment(stacks: stacks)
            assignments[live.displayID] = desks[key]
        }
        if desks[key] != nil { returningDesks.insert(key) }
    }

    private func openMissingApps(at location: TilingDesktopLocation, in restore: inout TilingDeskRestore) {
        let running = Set(NSWorkspace.shared.runningApplications.compactMap { $0.bundleURL?.path })
        for path in Set(restore.slots(for: location).map(\.path)).subtracting(running).sorted() where FileManager.default.fileExists(atPath: path) {
            let configuration = NSWorkspace.OpenConfiguration()
            configuration.activates = false
            NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: path), configuration: configuration) { _, _ in }
            restore.opened(path)
        }
    }

    private func publishDeskProgress(_ catalog: TilingDesktopCatalog, placing: TilingDesktopLocation? = nil) {
        guard let restore = deskRestore, !restore.quiet else { if deskProgress != nil { deskProgress = nil }; return }
        let visible = visibleDesktops(in: catalog)
        let rows = deskDisplays.compactMap { display -> TilingDeskProgress.Row? in
            guard let location = visible.keys.first(where: { $0.displayID == display.id }), restore.isWaiting(location) || restore.result(for: location) != nil else { return nil }
            let state: TilingDeskProgress.Row.State = location == placing ? .restoring : restore.result(for: location).map { .done(placed: $0.placed, total: $0.total) } ?? .next
            return .init(id: display.id, name: display.name, builtIn: display.builtIn, state: state)
        }
        let others = restore.waiting.subtracting(visible.keys).filter { location in
            catalog.desktops.contains { restore.saved(for: $0, in: catalog) == location }
        }.count
        let progress = TilingDeskProgress(rows: rows, otherDesktops: others)
        let next = progress.placing || others > 0 ? progress : nil
        if deskProgress != next { deskProgress = next }
    }
}
