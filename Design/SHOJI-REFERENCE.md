# Shoji reference exploration

> Since 0.8.0 DeskWisp no longer includes borders, glow, No peek, Clean Space, the hover bar, activate on hover or a reserved edge. Mentions below describe Shoji or earlier DeskWisp versions.

Explored 4 November 2026. Reference release: Shoji 1.5 (3 November 2026).

This is an independent behavior specification for DeskWisp's native window tools. It does not incorporate Shoji source code, branding, app icons, licensing, update service, website, or distribution claims.

## Evidence and limits

The public homepage's interactive desktop demo was operated in the in-app browser: initial tiling, menu panel, layout selection and General/Layout settings. Those are observed web demonstrations, not verification of Shoji's installed macOS app. The current documentation was read for the remaining behavior. The demo predates some documentation, notably Setups and newer portrait-screen behavior. Current guides take priority over the older demonstration where they disagree. No commercial download was installed, license purchased, or Accessibility permission changed for this research.

Sources: [homepage/demo](https://shojimac.com/), [documentation index](https://shojimac.com/docs/), [changelog](https://shojimac.com/changelog/).

## Core arrangement

| Layout | Documented behavior |
| --- | --- |
| Grid | One fills; two are left/right; three keep primary full-height left, second top-right, third bottom-right; four place first top-left, second top-right, third bottom-right, fourth bottom-left. |
| Columns | Full-height columns; primary left. |
| Rows | Full-width rows; primary top. |
| Side | Primary full-height left; others share one right-hand column. |
| Ultrawide Side | At width/height ≥ 2, three or more use two large windows plus a quarter-width right column; capacity up to five. |
| Portrait | Grid rotates the fold; Side keeps primary above others, up to five; Columns becomes Rows; row capacity three. Landscape/portrait choices are remembered separately. |

The primary starts at Half, 60% or Two-thirds; remaining tiles share the remainder. Default capacity is three. Typical laptop limits: Grid four, Columns three, Rows two, Side three; larger monitors: four, four, three, four. Minimum sizes can lower these. Initial window order is discovery/open order. Removing one preserves the remainder's order. Per-screen and per-Space choices persist.

Source: [How tiling works](https://shojimac.com/docs/guide/how-tiling-works/).

The documentation does not give a numeric laptop/large-monitor cutoff, an exact ultrawide primary-share equation, or a four-window portrait ordering. These require independent design decisions and must not be described as measured Shoji internals.

## Lifecycle and stacks

New windows on a full screen enter the active tile on top. Every member shares the tile frame. Closing, minimizing or floating the showing member reveals that tile's most recently used member; other tiles remain stable. Restoring a minimized member returns it to its former tile. Lowering capacity merges the last tile into its predecessor; raising it releases waiting members into tiles. Swaps exchange showing windows while stacks remain with tile positions. Resizing changes all stack members.

Command–Option drag adds to a stack. A segmented orange grip identifies members; its hover bar offers icon chips, previous/next, scrolling, closing and chip dragging. Closing uses the application's ordinary close action, including save prompts. Native app switching also updates the showing member. Float-overflow mode instead centers an extra window once until room becomes available.

Source: [Stacks](https://shojimac.com/docs/guide/stacks/).

## Moving and resizing

Command drag intentionally swaps, including across displays. Releasing Command during a drag cancels the swap intent. Ordinary same-screen dragging returns the window to its tile. Plain cross-screen dragging joins the destination only when it has room. Directional shortcuts choose a spatial neighbor; past an edge they follow macOS display arrangement. A full destination swaps or stacks according to preference. An unsuitable destination leaves the window in place and names the size constraint.

Source: [Rearranging](https://shojimac.com/docs/guide/rearranging/).

Dragging a shared edge redistributes neighboring space; outside edges do not change the layout. Keyboard grow/shrink moves shared edges incrementally. Sizes belong to tile positions, persist per display/Space, survive swaps and new windows, and return to the selected starting share with Reset sizes. App minimums bound resizing.

Source: [Resizing](https://shojimac.com/docs/guide/resizing/).

## Menu and settings

Observed demo menu: compact native-style light popover; app name, colored status and automatic-tiling switch; spatial screen miniature with app icons and active outline; four pictorial layout choices; pictorial capacity choices; disabled counts with a reason; three equal quick controls for Retile, Borders and Hover focus; Clean Space and No peek switches; front-app Tile switch; Settings, Keyboard shortcuts and Quit. Current docs add Setups. Preview Reset sizes appears only after custom sizing. The panel targets the display under the pointer.

Source: [Menu bar panel](https://shojimac.com/docs/getting-started/menu-bar-panel/).

Observed settings: translucent sidebar, grouped rounded light cards, pictorial layout/share/count selectors and radio overflow choices. Current documented defaults: Grid, three windows, Half primary, stack overflow, swap on full destination, eight-point gaps (0–24), no extra screen edges (0–200 per edge). Highlights offer none, active border, all borders or active glow; thickness 2–6, default three. Quick actions default on; hover focus off. Settings also includes keyboard editing, exclusions, learned app sizes and appearance.

Source: [Settings reference](https://shojimac.com/docs/reference/settings/).

Borders use the gaps, never the window content; spacing grows if necessary. Glow reserves at least four points. Exiting active tiling removes highlights immediately. Reserved screen edges can be per-display or shared, with a temporary strip while adjusting.

Source: [Appearance](https://shojimac.com/docs/guide/appearance/).

## Keyboard behavior

| Default | Action |
| --- | --- |
| ⌃⌥ arrows | Spatial swap or move to another display |
| ⌃⌥ Return | Make primary |
| ⌃⌥ ] / [ | Next / previous tiled window |
| ⌃⌥ backtick / ⇧ backtick | Next / previous stack member |
| ⌃⌥ = / − / 0 | Grow / shrink / reset sizes |
| ⌃⌥ F / ⇧F | Float-toggle / always-float rule |
| ⌃⌥ Z / D / P | Focus / No peek / Clean Space |
| ⌃⌥ R / T | Retile / toggle automatic tiling |
| ⌃⌥⌘ 1–5 | Capacity on active display |
| ⌥ Tab / ⇧Tab | Window switcher forward / backward |

All bindings can change or turn off. Prefixes include Control–Option, Option–Command and Control–Shift. Editing reports duplicates, system conflicts and known app menu conflicts; unavailable combinations remain available to their owner. Holding a shortcut executes once. Global combinations are registered with macOS rather than collecting typing.

Sources: [Keyboard shortcuts](https://shojimac.com/docs/reference/keyboard-shortcuts/), [Pause](https://shojimac.com/docs/guide/pausing/).

## Window actions and modes

Quick actions open after resting on a grip above the active window. The grip itself passes clicks through. Actions: Primary, Focus, Next screen (a display menu with three or more displays), Float/Tile; Option changes Float to Always float. Buttons teach the shortcut.

Source: [Hover bar](https://shojimac.com/docs/guide/hover-bar/).

Focus enlarges only the active window inside normal gaps, leaving underlying frames intact. It ends on toggle, another tiled activation, a new window, another arrangement command, or dragging. Its state belongs to its Space. Hover focus waits briefly, suspends during mouse-down and requires pointer movement after typing so a resting pointer cannot steal focus.

Source: [Focus](https://shojimac.com/docs/guide/focus/).

Tab View presents spatial display maps with app icons/names and temporary window titles; minimized windows occupy a separate row. Option–Tab initially selects the previously used window. Further Tab/Shift–Tab cycles, arrows move spatially across screens, releasing Option confirms, Escape cancels, Return/click confirms. Selecting minimized windows restores them. Titles are not persisted.

Source: [Tab View](https://shojimac.com/docs/guide/tab-view/).

No peek dims other windows and desktop across all screens while leaving active sheets, popovers, menus, menu bar and Dock usable. Dim range is 10–90%, default 50%; blur defaults on.

Source: [No peek](https://shojimac.com/docs/guide/no-peek/).

Clean Space displays a plain Graphite/Mist/Stone backdrop on the active display and enlarges the active window. Other windows remain intact behind it; other displays remain unchanged. Toggle restores the arrangement; sleep, lock and display disconnection cancel it.

Source: [Clean Space](https://shojimac.com/docs/guide/clean-space/).

## Saved setups

Setups save a name, apps, tile/display assignments, layout and sizes; no documents or window titles. Applying launches missing apps, unhides included apps and hides other apps without quitting. Missing displays fall back to a free display or a final stack. App windows fill their saved positions in order; duplicate-app windows may exchange places. Other-Space windows are not pulled across.

The screen can blur during launch, with Escape/Show My Screen dismissing it while placement continues. Blur clears after 20 seconds; missing-window notices appear after a minute. Applying updates the display's layout/capacity. A setup can be marked active or changed, put back, renamed, updated or deleted and assigned a shortcut. Resizing/stack switching does not count as a change.

Source: [Setups](https://shojimac.com/docs/guide/setups/).

## App and platform boundaries

Nonresizable, full-screen, minimized, dialog, sheet, panel and picture-in-picture windows stay outside tiling. Per-app exclusions and intentional floating are available. An always-float rule can match an app and a dialog-title prefix; confirmation shows the exact prefix to avoid accidentally excluding a project window.

Source: [Floating/exclusions](https://shojimac.com/docs/guide/floating/).

App size refusals are rechecked after settling before remembering a minimum. Transient nearly-screen-sized refusals are ignored. Splits accommodate minimums when possible; otherwise a window floats centered without reordering. Learned minima can decrease after later acceptance and can be forgotten. Feedback offers a different screen, fewer tiles or keeping the window floating.

Source: [Minimum sizes](https://shojimac.com/docs/guide/minimum-sizes/).

Each display has independent ordering, primary, sizes and capacity; spatial movement follows macOS display positions. Stage Manager pauses tiling, and switching it off resumes. Explicit pause leaves frames intact and removes borders. Secure Input can make global shortcuts unavailable; the panel explains this.

Sources: [Multiple displays](https://shojimac.com/docs/guide/multiple-displays/), [Pausing](https://shojimac.com/docs/guide/pausing/), [Troubleshooting](https://shojimac.com/docs/reference/troubleshooting/).

## DeskWisp implementation decisions

- Rebuild the native layout experience around the four layout families, display preview, capacity, stacks and immediate actions. Keep the selected DeskWisp identity and native accessibility.
- Automatic tiling requires an explicit user action and active tools. Merely launching DeskWisp must not rearrange windows. Pause and Undo cancel pending placement.
- Preserve instant Spaces and native capture shortcuts. Reject layout shortcut collisions with DeskWisp's reserved Space keys and screenshot bindings; never capture ordinary typing or primary mouse buttons.
- Retain explicit target-display selection and Undo. In 0.6.1 the old saved-slot and one-window editors and saved-layout reconnect automation were retired, leaving Tiling and Setups. Setup application remains explicit, preflighted and bounded; other Spaces and unrelated windows remain protected.
- Independently implement behavior; do not import Shoji code, assets, analytics, activity counters, licensing, login startup or online services. Those are outside the requested window-layout function.
- Keep source-derived expectations distinct from verified DeskWisp behavior. Unit geometry and compiler checks cannot replace live window tests, physical shortcut checks or multi-display/macOS testing.

## Implemented scope and remaining parity limits

This matrix describes the DeskWisp source reviewed during this change. “Implemented” means an actual native code path and control exist; it does not mean the behavior has been exercised against other applications on the owner's live desktop. Shoji itself was explored through its public documentation and interactive web demo, not its installed native app. DeskWisp should not be described as identical to Shoji.

| Area | DeskWisp implementation | Difference or remaining limit |
| --- | --- | --- |
| Layout families | Grid, Columns, Rows and Side; capacity, primary share, gap, portrait and ultrawide geometry; visual display preview and explicit display selection. | The undocumented large-monitor cutoff uses independent point-size thresholds. Exact portrait four-window ordering and ultrawide proportions are independent interpretations. |
| Display and Space settings | Layout settings are keyed by stable display, macOS Space and orientation; in-memory assignments are retained when switching desks. | Focus mode is discarded on Space changes rather than restored per Space. A display's last setting also supplies the fallback for a Space without a saved override. |
| Automatic reflow | Explicitly enabled while tools are active; window lifecycle observation and placement run away from the input tap's main run loop. Placement checks visible identities, preflights minimum sizes, skips unchanged frames and supports cancellation/rollback. | There is no live latency or physical-input claim. Start tools and automatic tiling remain deliberate DeskWisp actions. |
| Stacks | Shared tile frames, active-member cycling, primary promotion, app/window list, native close action and deliberate Command–Option drag-to-stack. | Minimized members are excluded from scans, so their original stack placement is not guaranteed on restoration. Hover-bar chips, chip dragging, middle-click close and clickable orange segments are not reproduced. |
| Dragging and resizing | A gesture must actually change the AX frame before it affects layout. Ordinary same-display dragging returns the window to its tile. Resizing the primary window updates the main split on release; Command/Option intent is read from the release event for swapping or stacking. | Neighboring tiles update after release rather than tracking every shared-edge movement. Secondary tiles do not have equivalent independent divider resizing. A plain drag into a full display leaves the window floating rather than returning it to its source tile. |
| Keyboard sizing | Grow/shrink adjusts the primary split; Reset returns it to half. Minimum fitting can adjust shared geometry before placement. | Grow/shrink is not a complete active-tile, every-shared-edge sizing system; secondary tiles and independently remembered divider positions do not have equivalent resizing semantics. |
| Cross-display movement | Next-display and directional movement; full destinations can swap the showing window or stack according to preference. Both sides of a swap are placed together. | Destination selection uses DeskWisp's layout ordering; it is not a measured replica of Shoji's landing-target rules. Three-plus-display hover actions cycle rather than expose Shoji's full destination menu. |
| Floating and exclusions | Explicit Float centers the window at a bounded comfortable size, respecting known minimums. Per-app exclusion, learned size display and Forget controls are available; dialogs, hidden apps, full-screen and unsuitable windows are excluded. | Automatic overflow preserves current positions instead of centering. Always float excludes the app; title-prefix dialog rules and Shoji's curated default exclusion list are not implemented. |
| Minimum sizes | AX minimum hints and refused-size learning; geometry preflight, complete placement checks and rollback when an application refuses. | A bounded background settling check distinguishes delayed responses from stable constraints, and transient AX failures stay retryable. Its exact timing is an independent implementation. Automatic lowering of learned minima and contextual “needs more room” suggestion cards are deferred. |
| Focus and presentation | Focus enlargement/restoration, No peek with adjustable dim/optional native material blur, and Clean Space with Graphite/Mist/Stone backdrops. Decorations pass ordinary input through. | These are visual tools, not a verified screen-sharing privacy barrier. Exact native overlay ordering, sheets/popovers, lock behavior and third-party app compatibility need live checks. |
| Tab View | Native window switcher grouped by display, app icons/names, previous-window selection, cycling, click/Return confirmation, modifier-release confirmation and Escape cancellation. | Uses a list/grid rather than a spatial desktop miniature. No minimized-window row, document-title labels or spatial arrow navigation. The interaction guidance and release behavior use Option rather than a complete configurable hold-key model. |
| Shortcuts | Editable/disableable per action; Carbon registration; duplicate, reserved screenshot/Space and enabled macOS shortcut protection; custom screenshot collision checks. Recorder captures only focused settings input. | No one-click prefix migration, free-key suggestions or inspection of other applications' menu commands. Key labels use the configured physical-code names. Registration failure reports unavailable combinations. |
| Appearance | DeskWisp teal identity, highlight modes, color presets, border thickness, dim amount, blur, spacing and one reserved screen edge per display. | Presets replace a free-form custom-color picker. Multiple simultaneous edge insets, a shared-all-displays switch, exact gap ranges and Shoji's app icons are outside this implementation. |
| Saved setups | Save/update/rename/delete app-and-layout snapshots across connected displays; explicit launch/unhide, bounded retries, exact capture matching, placement preflight, hiding other apps and Undo support. Tiling and Setups are the two layout workflows; the legacy editors and reconnect automation were retired in 0.6.1. | No setup-specific shortcuts or Shoji's launch blur/countdown. Disconnected displays are refused rather than remapped. Ambiguous duplicate-app windows after relaunch require a fresh capture; another window is never silently substituted. The wait is bounded to twelve seconds. |
| Data | Setups persist app paths, display settings and tile membership. Exact window references remain in memory. No window titles, document names, screenshots or contents are persisted by these features. | App paths and configuration remain local. No licensing, activity analytics, online service, automatic-login feature or Shoji assets were added. |

### Verification performed for the observation helper

`TilingObservation.swift` passed an isolated strict-concurrency typecheck with warnings treated as errors. A standalone lifecycle harness ran twenty-five start/update/stop cycles, then exercised an idle observer run loop and stopped it. The application snapshots were empty: this verified lifecycle behavior without requesting permissions, generating input or registering against real GUI windows. It did not verify live AX notification delivery, app-specific registration behavior, physical input responsiveness, multi-display movement or macOS permission grants.

The shortcut value tests separately exercised reserved native combinations, ordinary typing protection, duplicate/disabled bindings, corrupted preferences and collisions with customized screenshot shortcuts. These are automated data checks, not physical shortcut verification.

## AX placement investigation: primary-source evidence

The public references below informed an independent compatibility investigation; no source code was copied into DeskWisp.

- Apple's [`kAXPositionAttribute` documentation](https://developer.apple.com/documentation/applicationservices/kaxpositionattribute) defines the position using a global top-left origin at the menu-bar display. Negative vertical coordinates for a display above that origin are valid under that coordinate model. They are not, by themselves, evidence of a conversion defect.
- [Rectangle's frame-adjustment implementation](https://github.com/rxhanson/Rectangle/blob/main/Rectangle/AccessibilityElement.swift) and [yabai's window-frame implementation](https://github.com/koekeishiya/yabai/blob/master/src/window_manager.c) both perform size, position, then size writes to handle display constraints. Rectangle also has an immediate-placement path that can correct position after a final size adjustment. This supports investigating bounded frame repair; it does not establish that an extra position write fixes every refusal.
- [Rectangle's own Enhanced UI documentation](https://github.com/rxhanson/Rectangle/blob/main/TerminalCommands.md#control-enhanced-ui-handling) identifies animated AX updates as a cause of incorrect final window frames. [yabai's scoped helper](https://github.com/koekeishiya/yabai/blob/master/src/misc/helpers.h) reads the application's `AXEnhancedUserInterface` state, temporarily disables an enabled state around frame writes, then restores it. DeskWisp's compatibility treatment must restore the original state on success, failure and cancellation; permanent per-browser accessibility changes are outside this task.
- [yabai's event-loop implementation](https://github.com/koekeishiya/yabai/blob/master/src/event_loop.c) runs lifecycle work on a dedicated thread. This is primary-source precedent for background processing, not an Apple guarantee about every AX usage. The local Apple `AXUIElement.h` documents an observer run-loop requirement without stating a main-thread requirement for the attribute APIs.

An AX success status alone does not demonstrate that the requested frame settled. A stable mismatch can reflect app constraints, native animation/coalescing, or another placement restriction. Compare bounded readback and an adjustable blank native fixture before treating ordinary Finder or browser windows as permanently constrained. System Settings is listed among the utility apps excluded by [Shoji's own floating guide](https://shojimac.com/docs/guide/floating/), so its refusal to stretch should not determine whether general tiling works. The final live results belong in `VALIDATION.md`; this investigation is not a passing live result.


## Transient UI and first-open panel investigation (0.6.2)

The owner reported Chrome profile bubbles disappearing only while DeskWisp was active. A live comparison isolated automatic tiling: the bubble stayed open with mouse tools active and tiling paused, then closed with tiling enabled. The old observer forwarded popup lifecycle events into full reflow, and a successful unchanged pass still raised document windows. [Chromium’s profile menu implementation](https://github.com/chromium/chromium/blob/main/chrome/browser/ui/views/profiles/profile_menu_view_base.cc) and [bubble deactivation handling](https://github.com/chromium/chromium/blob/main/ui/views/bubble/bubble_dialog_delegate_view.cc) support that dismissal mechanism. No Chromium source was copied.

DeskWisp now distinguishes eligible document membership from temporary UI, keeps read-only scans inert, and raises only a newly showing stack front. The committed membership records the candidates actually processed per display, so a document appearing during placement remains pending. Destroy notifications still trigger a membership read after cache pruning; otherwise a closed window could remain until app activation. Transient focused references cannot dismiss Focus, and hover targeting uses real window order while preserving DeskWisp’s own interactive panels.

The cropped panel was consistent with a first-layout sizing race: its hosting view could grow after AppKit had anchored it. Apple documents the initial size copy in [NSPopover.contentSize](https://developer.apple.com/documentation/appkit/nspopover/contentsize) and hosting behavior in [NSHostingController.sizingOptions](https://developer.apple.com/documentation/swiftui/nshostingcontroller/sizingoptions). DeskWisp now measures the menu, selects the screen containing the actual icon anchor, fixes the viewport before [showing the popover](https://developer.apple.com/documentation/appkit/nspopover/show(relativeTo:of:preferredEdge:)), and scrolls later rows internally. Automated geometry and rendered viewport checks remain distinct from the owner’s live first-opening confirmation; see VALIDATION.md for exact build and results.
