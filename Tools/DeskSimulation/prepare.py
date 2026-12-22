"""Points copies of the tiling sources at the pretend Mac in World.swift.

Every replacement must match exactly once, so a change to the real code that
would leave a call to the real Mac in place stops the simulation instead."""
import pathlib, re, sys

root = pathlib.Path(sys.argv[1])

def body(name, signature, replacement):
    path = root / name
    text = path.read_text()
    assert text.count(signature) == 1, (name, signature, text.count(signature))
    start = text.index("{", text.index(signature) + len(signature) - 1)
    depth, end = 0, start
    while True:
        depth += {"{": 1, "}": -1}.get(text[end], 0)
        end += 1
        if depth == 0: break
    path.write_text(text[:start] + "{ " + replacement + " }" + text[end:])

body("Layouts.swift", "static func identifier(for screen: NSScreen) -> String {", "screen.localizedName")
body("Layouts.swift", "var isBuiltIn: Bool {", 'id == "lid"')
body("TilingWorkspace.swift", "static func current() -> Self? {", "World.shared.catalog()")
body("TilingWorkspace.swift", "func scanWorkspace() async -> TilingWorkspaceSnapshot? {", "await World.shared.snapshot()")
body("TilingWorkspace.swift", "static func all() -> Set<WindowReference>? {", "MainActor.assumeIsolated { Set(World.shared.windows.map(\\.reference)) }")
body("TilingAXWorker.swift", "func scanForTiling() async -> [Window] {", "await World.shared.scan()")
body("TilingAXWorker.swift", "func placeForTiling(_ placements: [Placement], captureUndo: Bool = true, token: TilingCancellationToken) async -> PlacementResult {",
     "await World.shared.place(placements, arranger: self, captureUndo: captureUndo, token: token)")
body("TilingAXWorker.swift", "func restoreForTiling(_ step: TilingUndoHistory<Original>.Step) async -> Bool {", "await World.shared.undo(step, arranger: self)")
body("TilingAXWorker.swift", "func frameForTiling(_ window: Window) async -> CGRect? {", "World.shared.windows.first { $0.reference == window.reference }?.frame")
body("TilingAXWorker.swift", "func focusedReferenceForTiling() async -> WindowReference? {", "nil")
body("TilingAXWorker.swift", "func topmostReferenceForTiling(at point: CGPoint) async -> WindowReference? {", "nil")
body("TilingAXWorker.swift", "func raiseForTiling(_ window: Window, activate: Bool = true, token: TilingCancellationToken? = nil) async {", "")
body("TilingAdmission.swift", "static func candidate(reference: WindowReference, path: String) -> TilingAdmission.Candidate? {", ".init(reference: reference, path: path, launchDate: Date(timeIntervalSinceReferenceDate: 1))")
body("TilingAdmission.swift", "static func sessionToken() -> String? {", '"simulation"')
body("TilingController.swift", "private func observeWindows() {", "")
body("TilingController.swift", "var stageManagerActive: Bool {", "false")
