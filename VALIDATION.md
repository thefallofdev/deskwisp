# DeskWisp validation

## 0.6.2 — native popups and menu-bar sizing, 4 November 2026

- Reproduced Chrome’s profile bubble disappearing with automatic tiling enabled, while it stayed open with only tiling paused and mouse tools still active. The old path reflowed and raised document windows for temporary popup events. Filtered known nonstandard window creation/focus, made unknown lifecycle hints read-only, and removed ordinary/no-change document raises. Only newly showing stack fronts require presentation.
- Membership records only candidates processed by a completed pass, per display. New documents discovered by focus reads or during an awaited placement remain pending. Forced Space/display changes queue behind a cancelled busy pass. Native stack selection updates presentation order; stale geometry replies cannot float a window after its expected frame changes. Hover respects real window order and DeskWisp’s interactive panels.
- Live close testing exposed a prune-before-destroy race: a callback could be dropped after its cached window was removed. The final worker forwards every destroy hint to read-only membership validation, even if the reference is no longer cached. This does not give temporary popups permission to move documents.
- The menu-bar panel now measures before its first show, selects the display containing the icon anchor, fixes its screen-bounded viewport and scrolls later rows internally. All 80 tests pass (65 prior, 9 event/scheduling regressions, 6 popover geometry tests). Complete native typecheck, optimized isolated candidate build, non-posting self-test, script syntax and strict signature verification pass. Installed executable SHA-256: `f8a94837e9e99145f21ae8996c5792d8c2d1c4c0f5585885f6a8f773300f7484`.
- Rendered 22 inert native UI states, including first-measurement and short-screen menu viewports in both themes. Inspected ordinary/compact layouts and viewport headers, action-label fitting and scroll overflow. The owner confirmed the panel opens fully on the affected monitor on the initial UI-identical 0.6.2 candidate; the only subsequent source change removed the close-cache early return. General now displays the actual bundle version.
- Installed the tested candidate, retained previous bundles under ignored `.build/backups/`, and restarted the unchanged final GUI after the owner refreshed its existing Device Control grant. Tools and automatic tiling are active. A temporary empty Chrome New Tab window was automatically assigned a second tile; closing only that window returned the list to one Chrome window within several seconds, without another Chrome/app activation or a manual retile. No existing tab or document was closed or changed.
- [PR #10](https://github.com/thefallofdev/deskwisp/pull/10) merged after the [hosted core tests and app/showcase typechecks passed](https://github.com/thefallofdev/deskwisp/actions/runs/41887955023). The older hosted compiler initially rejected an ambiguous numeric division; explicit CGFloat operands fixed compatibility. Rebuilding an isolated candidate after that annotation produced a byte-identical executable to the running final bundle, so the active app and grant were left untouched.
- The owner confirmed on the unchanged final build that Chrome’s profile menu stays open during normal foreground use, wheel scrolling and Command + Mouse 4/5 still work immediately as before. Input tap, scroll engine, Spaces, screenshot handling and placement/minimum-size transaction logic are unchanged. No personal desktop captures, app bundles or build outputs are committed; earlier verified versions below remain historical evidence.

## 0.6.1 — two layout workflows, 4 November 2026

- Window layouts now contains only Tiling and Setups. Removed the Saved layouts and One window views, their app-model actions and menu commands, legacy app-library loading and saved-layout reconnect restoration. Old local legacy preferences are neither read nor deleted. Shared geometry/selection compatibility types remain covered by the existing tests.
- Setups now explains saving apps, tile/display positions, layout and spacing; opening launches missing apps and hides other apps without quitting, with Undo support. Document contents, titles and screenshots are not saved. Setup execution behavior is unchanged and is not newly certified by this UI cleanup.
- All 65 Swift Testing tests pass. Complete native app typecheck, optimized isolated candidate build, non-posting self-test, script syntax and strict signature verification pass on Apple Swift 6.4 / macOS 27.2. Installed executable SHA-256: `60b71b438da1c7da9ca8b73a3e8b7128ff612da7c9f2f96ccaea76ac77215cfe`.
- Eighteen inert native UI states rendered. Reviewed ordinary 1060 × 870 and compact 940 × 750 tiling and Setups in light/dark; six published images were refreshed. Opened the installed GUI and verified the two-segment picker and Setups empty state and explanation. No new setup was saved or applied during this check.
- Installed the exact tested candidate at the checkout's `DeskWisp.app`; retained the previous 0.6 bundle in ignored `.build/backups/`. After the owner refreshed that same app entry, restarted this unchanged bundle through its Quit menu and resumed tools. The GUI recognizes access and reports tools and automatic tiling active. Display 2 was on a different Space: kept that Space’s Grid / three-window / eight-point settings, with its visible Royal TSX window tiled; the earlier Notes/Calendar/Terminal Space retains Side / three-window / eleven-point settings. No window was pulled from another Space and no grant was changed programmatically. Input/scroll/Spaces/screenshot implementation and tiling geometry/placement code are unchanged; the owner confirmed after this restart that wheel scrolling and Command + Mouse 4/5 work immediately as before.

- PR #9 and the subsequent main workflow reported failure, but their native-check jobs remained queued with no executed steps or logs; hosted verification is unconfirmed. The local checks above passed. [Main workflow record](https://github.com/thefallofdev/deskwisp/actions/runs/41881076411).

## 0.6 — Shoji-style window tiling, 4 November 2026

- Explored Shoji 1.5 through its current guides and interactive web demo. `Design/SHOJI-REFERENCE.md` records sources, observed versus documented behavior, implementation choices and remaining parity limits. The commercial native Shoji app was not installed; exact parity is not claimed.
- All 65 Swift Testing tests pass. Coverage includes four adaptive geometries, capacity/orientation rules, stable stacks and exact reconstruction, known-minimum fitting, preference migration/corruption, setup privacy, shortcut conflicts, cancellation/manual movement, late rollback versus Undo, delayed native responses and scoped Accessibility-mode restoration.
- Complete native app typecheck, optimized candidate build, non-posting self-test and strict signature verification pass on Apple Swift 6.4 / macOS 27.2. Final installed executable SHA-256: `1c2184abdb696be81052f45ed05a2203a998f4196d7d6f055877ccbfff898f43`.
- Twenty-two inert native UI states rendered successfully. Ordinary 1060 × 870 and compact 940 × 750 tiling, Setups and menu were inspected in light/dark; the shortcut editor was inspected separately. Published layout images were refreshed without replacing other module screenshots. Fixture Active/tiling states illustrate the interface and never establish live input access.
- Opened the compiled GUI, exercised Grid → Rows → Grid capacity controls, and checked the actual 0.6 General page. After the user removed/re-added the exact installed bundle's Device Control entry, the unchanged final bundle was restarted and tools started. No permission was granted programmatically.
- Final-build live tests arranged Finder and Royal TSX in two tiles, enlarged/restored Finder with Focus, merged those windows into a shared tile, and cycled its showing member. System Settings retained its fixed width and was left floating, with the refusal explained. No peek and Clean Space were toggled on/off; these checks do not certify a screen-sharing privacy barrier.
- Automatic tiling ran across connected visible desktops. Chrome and TextEdit were arranged on the third display. Creating one empty temporary TextEdit document added a third tile automatically; closing only that temporary document reflowed the remaining two windows. No file or user document content was created or changed.
- Live Undo after the closed temporary document reported that a captured window had closed, as expected. A separate final automatic layout/Undo cycle kept all captured windows open and reported “Previous window positions restored.” Automatic tiling was left off, with input tools active and Grid / three-window / Half / eight-point defaults restored on the two external displays.
- The user confirmed on the unchanged final build that wheel scrolling and Command + Mouse 4/5 still work immediately as before. On the initial 0.6 candidate they also confirmed Command + middle click. The input controller, scroll algorithm, Space switcher, gesture backend and screenshot implementation were not rewritten; native screenshot preferences were not changed during this work.
- Earlier live candidates exposed false refusals from short AX deadlines, immediate geometry reads and Accessibility animation mode. The final worker waits for bounded settling, distinguishes transient errors from stable constraints, retries compatible windows on the selected display and temporarily suppresses an already-enabled app-level Enhanced UI flag only during a transaction, restoring the original flag on every exit. Native reads/observation/writes remain away from the input tap's main run loop. No physical latency benchmark is claimed.
- Installed the verified candidate as the checkout's `DeskWisp.app`. No bundle existed there at initial installation; earlier 0.6 candidates are retained under ignored `.build/backups/`. Original SpaceSnap and SpaceSnap Next directories were untouched. No personal documents, live desktop captures or app bundles are committed.
- Physical dock reconnection, directional cross-display swaps, saved-Setup launch/hide restoration and broader app/device/OS compatibility still need live coverage. Existing saved layouts and one-window inset remain available. Advanced stack gestures, complete shared-edge sizing, spatial/minimized Tab View and setup shortcuts/fallbacks differ from Shoji, as detailed in the reference matrix. Earlier verified baselines below remain unchanged history.

## 0.5 — independent screenshot shortcuts, 17 September 2026

- All 28 Swift Testing tests pass. New coverage verifies independent capture destinations, exact modifier matching, disabled controls, custom number/modifier shortcuts, duplicate and reserved-shortcut rejection, corrupt settings, isolated settings migration, precedence of the screenshot-specific destination, legacy backup migration, and preservation of absent/explicit native preference values.
- Complete native app typecheck, candidate build, non-posting self-test and strict signature verification pass. The self-test reads native screenshot actions 28–31 and confirms their available bindings on this Mac without posting input.
- The Screenshot page was visually reviewed in light and dark mode and at the 940 × 750 minimum window size. Ten refreshed native showcase exports use an inert fixture that neither reads user preferences nor posts input.
- Corrected installed executable SHA-256: `b1ee5a38620bf3880cce13047a9dc6413c9350f054f15210aae5811b41a09de2`.
- The Space gesture backend, scrolling implementation and layout engine are unchanged. The existing input controller now routes configured screenshot shortcuts to tagged native screenshot key events and suppresses repeat presses until key-up.
- The updated bundle is installed. After the user refreshed Device Control, the unchanged app was restarted and tools started successfully. The live Screenshots page was checked with controls active. The previous verified 0.4 bundle is retained outside the repository.
- Live setup/restore verification passed: recommended setup set the native destination to `file` and thumbnails to `true`; restoring the saved setup returned exactly to `clipboard` and `false` and disabled overrides. Use macOS defaults returned to files/thumbnails with overrides off. Recommended settings were then re-enabled. No native save-folder preference was changed.
- The initial full-screen check exposed that macOS 27's separate `target-screenshot` remained `clipboard` despite the legacy `target` being `file`. The correction includes that key in setup, readiness checks and exact restoration, migrates the earlier backup before touching the new key, and notifies SystemUIServer of preference changes.
- Live setup/restore on the corrected build verifies both destination keys switch to `file` with thumbnails on, then return to `clipboard` with thumbnails off. The earlier backup migrates correctly, and `target-screenrecording` stays unchanged.
- After refreshing the corrected build's Device Control entry, the user confirmed the thumbnail fix: “all set. confirmed after refreshing.” The verified recommended setup is ⌘⇧4 → clipboard only and ⌘⇧3 → file with the editable thumbnail. No further executable changes were made after this confirmation.
- Custom alternative shortcuts have automated routing coverage but were not physically exercised. No screenshot pixels, clipboard contents or user screen captures are collected by DeskWisp or committed to the repository.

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
