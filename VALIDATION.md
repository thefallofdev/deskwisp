# DeskWisp validation

## 0.4 — cross-monitor layouts, 17 September 2026

- All 23 Swift Testing tests pass, including cross-display candidate selection, complete preflight, ambiguous/missing/reused windows, remembered window identity, old preset migration, stable reconnect detection, docking notification bursts, multiple monitor arrivals, cancellation and competing automatic layouts.
- Complete native app typecheck, candidate build, non-posting gesture self-test and strict code-signature verification pass on macOS 27 beta.
- The mouse controller, scroll engine, Space switcher and gesture backend are unchanged.
- Updated native layout exports were visually checked with the reconnect toggle and Move & align action. Existing portfolio exports and README now show 0.4.
- Candidate executable SHA-256: `fd579611bd48a3384d5cb3bb4b2376d7e2e4d5003ac7fbdb17894afa870155eb`.
- The new bundle is installed. After the user refreshed its existing Device Control entry, the app reported Active but the mouse controls were unresponsive. Quitting and reopening the same bundle, then starting tools, restored them without rebuilding or refreshing permissions again. The user confirmed Command + Mouse 4/5, Command + middle click and scrolling were working. The Spaces page reported a completed switch in 10 ms. This verifies the recovery, not its underlying macOS cause. The previous local build is retained outside the repository.
- The live Move & align check stopped at preflight with an unavailable remembered Terminal window; no windows were moved. Successful cross-monitor movement and Undo still need live verification with all assigned windows visible.
- A physical undock/redock cycle has not yet been verified. The reconnect state machine is tested with simulated topology changes; that does not establish real dock timing or window behaviour.

## 0.3 baseline — 16 September 2026

### Automated

- Compiles with Apple Swift 6.4 on macOS 27 beta 26A5406e.
- Space gesture self-test passes for event phases, directions, payloads, and event tags; posts no input.
- GestureCore.swift is byte-identical to the previously live-tested SpaceSnap Next backend.
- 14 Swift Testing tests cover exact mouse modifiers, distance conservation at 60/120/144 Hz, reversal and cancellation, repeated-tick blending, bounded cadence acceleration, settings migration, saved-layout compatibility, monitor ownership, overlapping occluders, geometry for 2–6 slots in every style, and layout detection / assignment order.
- Detection test reproduces the approximate geometry in the user’s screenshot: Terminal upper left, Calendar lower left, Notes occupying the right. No screenshot contents are in the test data.

### Native UI

- Inspected the running branded app, layout editor, scrolling page and simplified Spaces page.
- Verified three physical displays appear with distinct numbers, names, workspace dimensions, and their relative positions.
- Verified migration of existing app assignments and mouse actions, and recommended Smooth values (speed 1×, response 0.065).
- Align / Undo remain visible while the editor scrolls.

### Live verification

The previous SpaceSnap Next build was user-verified for immediate Spaces and interaction, mouse mappings, Apply / Undo, and drag-to-slot assignment. These results do not by themselves verify DeskWisp’s new scrolling engine or detector.

DeskWisp’s Device Control switch initially showed On while the GUI process still reported no access. Restarting did not resolve it. Removing and re-adding only DeskWisp’s existing entry, pointing to the unchanged final build, restored access. No other permission entries were changed.

- Quit SpaceSnap Next and started DeskWisp. Its UI reports Active, and process inspection confirms DeskWisp is the sole running SpaceSnap-family input controller; Mac Mouse Fix Helper is stopped.
- Current-window detection on Display 2 (LS27A800U (1), 1920 × 1080 workspace) found Terminal upper left, Calendar lower left, and Notes full-height right.
- The detector selected Focus right, populated all three slots in position order, and estimated the focus share at 55%.
- Align windows reported “3 windows aligned on LS27A800U (1).”
- Undo reported “Previous window positions restored.” The original arrangement was left restored and the detected preset remains saved.
- Saved the live native UI preview to Design/layout-preview.jpg; it contains app identities and layout geometry only.

The user confirmed on the Logitech G Pro Superlight: “Scrolling feels good; Spaces still instant.” The recommended Smooth preset remains the default. This validates the reported feel and Space-switching behaviour on this user’s current setup; it does not claim exact Mac Mouse Fix parity across devices or applications. No source or executable changes were needed during this verification.

### Build identity

- Final executable SHA-256: `95aadaf5b27ffc7c7f9b4d5007f4580c09f1ac8f4b55e7141160d37371d70f45`.
- `codesign --verify --deep --strict` passes.
- Original SpaceSnap and SpaceSnap Next applications were not rebuilt or altered.
