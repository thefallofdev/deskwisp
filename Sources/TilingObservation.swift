import Cocoa
import ApplicationServices

struct TilingObservedApplication: Sendable, Equatable {
    let pid: Int32
    let path: String
}

// Construction is inert. Starting tools supplies an application snapshot, which
// starts the observer thread. Pause invalidates even already-enqueued callbacks.
@MainActor final class TilingObservation {
    private let onEvent: @MainActor (WindowReference?, String) -> Void
    private var worker: TilingObservationWorker?
    private var generation: UInt64 = 0

    init(onEvent: @escaping @MainActor (WindowReference?, String) -> Void) {
        self.onEvent = onEvent
    }

    deinit { worker?.stop() }

    func update(applications: [TilingObservedApplication]) {
        if worker == nil {
            generation &+= 1
            let currentGeneration = generation
            worker = TilingObservationWorker { [weak self] reference, name in
                Task { @MainActor [weak self] in
                    guard let self, self.generation == currentGeneration, self.worker != nil else { return }
                    self.onEvent(reference, name)
                }
            }
        }
        var seen: Set<Int32> = []
        worker?.update(applications.filter { $0.pid > 0 && seen.insert($0.pid).inserted })
    }

    func stop() {
        generation &+= 1
        worker?.stop()
        worker = nil
    }
}

// AX objects and their mutable registration state belong exclusively to the
// private run-loop thread. Only the pending snapshot, run-loop handle and stop
// flag cross threads, protected by commandLock. Callbacks contain value data.
private final class TilingObservationWorker: @unchecked Sendable {
    private struct ApplicationObservation {
        let observer: AXObserver
        let application: AXUIElement
        var registrations: Set<String> = []
    }

    private let commandLock = NSLock()
    private var pendingApplications: [TilingObservedApplication]?
    private var stopping = false
    private var runLoop: CFRunLoop?
    private var thread: Thread?
    private let deliver: @Sendable (WindowReference?, String) -> Void

    // The following properties are accessed only on the private thread.
    private var applications: [Int32: ApplicationObservation] = [:]
    private var windows: [WindowReference: AXUIElement] = [:]
    private var registrations: [WindowReference: Set<String>] = [:]
    private var attempts: [WindowReference: Int] = [:]
    private let appNotifications = [kAXWindowCreatedNotification, kAXFocusedWindowChangedNotification,
                                    kAXApplicationHiddenNotification, kAXApplicationShownNotification]
    private let windowNotifications = [kAXUIElementDestroyedNotification, kAXMovedNotification, kAXResizedNotification,
                                       kAXWindowMiniaturizedNotification, kAXWindowDeminiaturizedNotification]

    init(deliver: @escaping @Sendable (WindowReference?, String) -> Void) {
        self.deliver = deliver
        let thread = Thread { [weak self] in self?.run() }
        thread.name = "DeskWisp window notifications"
        thread.qualityOfService = .userInitiated
        self.thread = thread
        thread.start()
    }

    func update(_ snapshot: [TilingObservedApplication]) {
        commandLock.lock()
        guard !stopping else { commandLock.unlock(); return }
        pendingApplications = snapshot
        let loop = runLoop
        commandLock.unlock()
        if let loop {
            CFRunLoopPerformBlock(loop, CFRunLoopMode.defaultMode.rawValue) { [weak self] in self?.drain() }
            CFRunLoopWakeUp(loop)
        }
    }

    func stop() {
        commandLock.lock()
        stopping = true
        pendingApplications = nil
        let loop = runLoop
        commandLock.unlock()
        if let loop {
            CFRunLoopPerformBlock(loop, CFRunLoopMode.defaultMode.rawValue) { CFRunLoopStop(loop) }
            CFRunLoopWakeUp(loop)
        }
    }

    private var isStopping: Bool {
        commandLock.lock()
        defer { commandLock.unlock() }
        return stopping
    }

    private func run() {
        let loop = CFRunLoopGetCurrent()!
        var context = CFRunLoopSourceContext(version: 0, info: nil, retain: nil, release: nil,
                                             copyDescription: nil, equal: nil, hash: nil,
                                             schedule: nil, cancel: nil, perform: { _ in })
        guard let keepAlive = CFRunLoopSourceCreate(nil, 0, &context) else { return }
        CFRunLoopAddSource(loop, keepAlive, .defaultMode)
        commandLock.lock()
        runLoop = loop
        let cancelled = stopping
        commandLock.unlock()
        if !cancelled {
            CFRunLoopPerformBlock(loop, CFRunLoopMode.defaultMode.rawValue) { [weak self] in self?.drain() }
            CFRunLoopRun()
        }
        for observation in applications.values {
            CFRunLoopRemoveSource(loop, AXObserverGetRunLoopSource(observation.observer), .defaultMode)
        }
        applications.removeAll(); windows.removeAll(); registrations.removeAll(); attempts.removeAll()
        CFRunLoopRemoveSource(loop, keepAlive, .defaultMode)
        CFRunLoopSourceInvalidate(keepAlive)
        commandLock.lock()
        runLoop = nil
        thread = nil
        pendingApplications = nil
        commandLock.unlock()
    }

    private func drain() {
        commandLock.lock()
        let snapshot = stopping ? nil : pendingApplications
        pendingApplications = nil
        commandLock.unlock()
        guard let snapshot else { return }
        let live = Set(snapshot.map(\.pid))
        for pid in applications.keys.filter({ !live.contains($0) }) {
            if let observation = applications.removeValue(forKey: pid) {
                CFRunLoopRemoveSource(CFRunLoopGetCurrent(), AXObserverGetRunLoopSource(observation.observer), .defaultMode)
            }
            for reference in windows.keys.filter({ $0.pid == pid }) {
                windows.removeValue(forKey: reference)
                registrations.removeValue(forKey: reference)
                attempts.removeValue(forKey: reference)
            }
        }
        for app in snapshot {
            guard !isStopping else { return }
            observe(app)
        }
    }

    private func observe(_ app: TilingObservedApplication) {
        if applications[app.pid] == nil {
            var observer: AXObserver?
            guard AXObserverCreate(app.pid, { _, element, notification, context in
                guard let context else { return }
                let worker = Unmanaged<TilingObservationWorker>.fromOpaque(context).takeUnretainedValue()
                worker.received(element, name: notification as String)
            }, &observer) == .success, let observer else { return }
            let application = AXUIElementCreateApplication(app.pid)
            AXUIElementSetMessagingTimeout(application, 0.05)
            applications[app.pid] = ApplicationObservation(observer: observer, application: application)
            CFRunLoopAddSource(CFRunLoopGetCurrent(), AXObserverGetRunLoopSource(observer), .defaultMode)
        }
        guard var observation = applications[app.pid] else { return }
        let context = Unmanaged.passUnretained(self).toOpaque()
        for name in appNotifications where !observation.registrations.contains(name) {
            guard !isStopping else { return }
            let result = AXObserverAddNotification(observation.observer, observation.application, name as CFString, context)
            if result == .success || result == .notificationAlreadyRegistered { observation.registrations.insert(name) }
        }
        applications[app.pid] = observation

        // Exactly one window-list fetch per application per update. Failed
        // registrations get at most three update attempts, never a poll.
        guard !isStopping else { return }
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(observation.application, kAXWindowsAttribute as CFString, &value) == .success,
              let current = value as? [AXUIElement] else { return }
        var live: Set<WindowReference> = []
        for element in current {
            guard !isStopping else { return }
            AXUIElementSetMessagingTimeout(element, 0.05)
            let standard = standardWindow(element)
            guard let reference = reference(for: element) ?? windows.first(where: { CFEqual($0.value, element) })?.key else { continue }
            if standard == nil {
                // A transient read failure cannot erase a known document's
                // destroy/minimize registrations while it is still present.
                if windows[reference] != nil { live.insert(reference) }
                continue
            }
            guard standard == true else { continue }
            let discovered = windows[reference] == nil
            live.insert(reference)
            windows[reference] = element
            let registered = registrations[reference] ?? []
            guard registered.count < windowNotifications.count, (attempts[reference] ?? 0) < 3 else { continue }
            attempts[reference, default: 0] += 1
            for name in windowNotifications where !(registrations[reference] ?? []).contains(name) {
                guard !isStopping else { return }
                let result = AXObserverAddNotification(observation.observer, element, name as CFString, context)
                if result == .success || result == .notificationAlreadyRegistered { registrations[reference, default: []].insert(name) }
            }
            // A creation callback can precede readable role/ID metadata. This
            // later window-list snapshot recovers that document once, without
            // treating unknown metadata itself as an instruction to arrange.
            if discovered { deliver(reference, kAXWindowCreatedNotification) }
        }
        for reference in windows.keys.filter({ $0.pid == app.pid && !live.contains($0) }) {
            windows.removeValue(forKey: reference)
            registrations.removeValue(forKey: reference)
            attempts.removeValue(forKey: reference)
        }
    }

    private func reference(for element: AXUIElement) -> WindowReference? {
        var id: CGWindowID = 0
        var pid: pid_t = 0
        guard AXUIElementGetPid(element, &pid) == .success,
              windowIDForAX(element, &id) == .success, id != 0 else { return nil }
        return WindowReference(id: id, pid: pid)
    }
    private func standardWindow(_ element: AXUIElement) -> Bool? {
        func string(_ key: String) -> String? {
            var value: CFTypeRef?
            guard AXUIElementCopyAttributeValue(element, key as CFString, &value) == .success else { return nil }
            return value as? String
        }
        return TilingWindowEventPolicy.standardWindow(role: string(kAXRoleAttribute), subrole: string(kAXSubroleAttribute))
    }

    private func received(_ element: AXUIElement, name: String) {
        guard !isStopping else { return }
        if name == kAXWindowCreatedNotification, !TilingWindowEventPolicy.inspectCreation(isStandard: standardWindow(element)) { return }
        let reference: WindowReference?
        if name == kAXFocusedWindowChangedNotification {
            var pid: pid_t = 0
            var value: CFTypeRef?
            if AXUIElementGetPid(element, &pid) == .success,
               let application = applications[pid]?.application,
               AXUIElementCopyAttributeValue(application, kAXFocusedWindowAttribute as CFString, &value) == .success,
               let value, CFGetTypeID(value) == AXUIElementGetTypeID() {
                let window = value as! AXUIElement
                AXUIElementSetMessagingTimeout(window, 0.05)
                guard standardWindow(window) == true else { return }
                reference = self.reference(for: window)
            } else { reference = nil }
        } else {
            reference = self.reference(for: element) ?? windows.first(where: { CFEqual($0.value, element) })?.key
        }
        if name == kAXUIElementDestroyedNotification, let reference {
            // A window-list refresh may prune this cache before its queued
            // destroy callback. Cleanup must not suppress the membership read.
            windows.removeValue(forKey: reference)
            registrations.removeValue(forKey: reference)
            attempts.removeValue(forKey: reference)
        }
        guard !isStopping else { return }
        deliver(reference, name)
    }
}
