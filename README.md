# DeskWisp

A native macOS toolkit for mouse controls, instant Spaces and window tiling. Development preview 0.11.0, built for Apple Silicon and macOS 27.

Repository: [thefallofdev/deskwisp](https://github.com/thefallofdev/deskwisp) (private).

<img alt="DeskWisp Windows page: a map of the connected displays with layout, window count and spacing." src="Design/Screenshots/deskwisp-01-windows@2x.png" width="940">

[Screenshot gallery](Design/Screenshots/README.md) · Native UI exports, rendered at 2× with demo settings.

## Start

Install or update on any Apple silicon Mac with macOS 27:

```sh
zsh -c "$(gh api repos/thefallofdev/deskwisp/contents/install.sh -H 'Accept: application/vnd.github.raw')"
```

The repository is private, so the Mac needs the GitHub CLI once: `brew install gh && gh auth login`. The command installs the newest release in Applications (or your own `~/Applications` when the account is not an administrator), checks its checksum and signature, keeps your settings and opens it. `Tools/release.sh` publishes a new release from the merged `main` commit.

To build from source instead, run `./build.sh`, then open **DeskWisp.app** from this checkout; Spotlight may also list older builds and backups. On first launch it opens System Settings → Privacy & Security → **Device Control and Data Access** and shows you how to drag it into the list; it then restarts and turns its tools on. Turn off Mac Mouse Fix and quit SpaceSnap / SpaceSnap Next; DeskWisp waits while another app controls the mouse and resumes when it quits. Closing the window keeps the tools in the menu bar; Pause or Quit restores ordinary input.

DeskWisp starts at login, quietly in the menu bar with its tools on. Automatic tiling resumes only if it was on. Turn login start off in **General**, which also shows the health of each tool and exports or imports settings as one file. Mouse and scrolling settings from SpaceSnap Next are imported on first use. The scrolling engine starts at the recommended Smooth preset; mouse mappings and scrolling direction are preserved. Existing apps and their settings remain intact.

`./build.sh` signs with an Apple Development or Developer ID identity when this Mac has one, so the Device Control grant can carry over to later builds. Moving from an ad hoc build needs one last refresh of the grant. Without an identity it signs ad hoc, and each rebuild can invalidate the grant. Choose a specific identity with `git config --local deskwisp.signingIdentity <hash>`. Public distribution still needs Developer ID signing and notarization.

Back and Forward are sent only to browsers, Finder and similar apps that use ⌘[ and ⌘] for history; other apps receive the normal mouse button. If macOS briefly interrupts mouse input, DeskWisp resumes by itself, and stops only after repeated interruptions. An unconfirmed Space change is retried on the next press; after three in a row, the normal macOS switch is used for 30 seconds.

## Window layouts: arrange automatically

The menu-bar panel and the **Windows** page follow Shoji’s four-layout workflow. Click a display on the map, then choose Grid / Columns / Rows / Side, a window capacity, the main window’s share and spacing. The map responds immediately. While you adjust spacing, placements finish in order and then apply the latest value on the selected display, preserving app-to-tile assignments. Portrait and ultrawide displays adapt their geometry; settings are remembered per display, Space and orientation.

**Retile** reflows the eligible windows on the visible desktops once. For ongoing arrangement, turn on **Automatic tiling**. **New windows → Join the layout** is the default. Choose **Stay floating** to keep one-off windows at their native position, including an extra window from an app already tiled. Use **Windows here → Add to tiling** to admit an individual window. Retiling, spacing edits and Space changes respect that choice. Closing or minimizing a managed window lets the remaining tiles reflow. A click during an automatic pass stops it, and the pass finishes when you release the button. **Undo** (**⌃⌥U**) goes back one move at a time, up to 20, and keeps tiling on; undoing the first pass on a desk returns to the untiled windows and pauses tiling. A window that joined with the undone move stays floating. Explicit Pause and Undo cancel queued moves.

Float preserves the exact managed windows across a DeskWisp restart in the same login session. A replacement window or a restarted application does not inherit membership merely because its app name matches; use Add to tiling, or let its desk go back when you dock. The local session ledger validates the window ID, owner process, app path and owner launch date; no document titles or contents are read or saved.

Browser profile menus, extension popups, dialogs and sheets keep their native focus. Automatic reflow reacts to changes in eligible document windows; temporary popups and unchanged window scans do not raise the document window beneath them.

The window list lets you activate a stack member, make it primary, float a window, move it to the next display or exclude its app. Command-drag swaps windows; Command–Option-drag joins a stack. Text selection and ordinary app gestures never count as a window drag. A same-display titlebar drag returns to its tile; changing the primary split takes effect on release. Main-window size shortcuts and shared minimum-size fitting handle further adjustments.

**Focus** enlarges the active window. **Tab View** switches between visible windows grouped by display. DeskWisp draws nothing else over your apps: no borders, dimming or hover controls.

The menu-bar panel measures its size before opening and follows the monitor containing its icon. Its header stays reachable on short displays, with extra controls available by scrolling.

Learned application minimum sizes can be reviewed and forgotten. Windows that refuse a tile remain floating after the attempted transaction is rolled back.

Keyboard settings record only while their control is focused. Defaults use **⌃⌥** plus arrows to swap, Return for primary, brackets for windows, backtick for stacks, Z for Focus, R to retile, U to undo and T to toggle tiling. **⌃⌥⌘1–5** changes capacity; **⌥Tab** opens Tab View. Each can change or turn off. Reserved Spaces, screenshots, duplicate bindings and enabled macOS shortcuts stay protected.

Window reads, observation and automatic moves run away from the input tap’s main run loop. Every placement checks exact visible window identities and known minimum sizes; cancellation is checked between application messages. The final preview has live coverage for tiling, stacks, focus, automatic window lifecycle changes and Undo on the owner’s Mac, and the user confirmed scrolling and Space shortcuts remain immediate. Broader app/device compatibility and physical docking still need verification.

DeskWisp independently implements this workflow and keeps its own identity. The [reference exploration and parity matrix](Design/SHOJI-REFERENCE.md) distinguishes documented Shoji behavior from DeskWisp’s implementation and remaining differences; this is not a claim of exact Shoji parity.

## Desks: windows go back when you dock

<img alt="DeskWisp Desks page: every desktop on three displays with its windows, and switches for restoring." src="Design/Screenshots/deskwisp-02-desks@2x.png" width="940">

A desk is where your windows sit for one set of connected displays: your docked desk, the laptop on its own, or another dock. DeskWisp keeps each one up to date while its tools are on, with or without automatic tiling. There is nothing to name, capture or open.

- **When the displays connect,** DeskWisp waits for them to settle and puts the windows on visible desktops back. macOS only lets apps move windows that are on screen, so every other desktop goes back when you switch to it. The panel shows progress and has **Stop and leave as is**.
- **You always win.** A click pauses the restore until you let go, a window you drag stays where you put it, and a layout command ends the restore for the desktops on screen. Undo works as usual.
- **Tiled windows** return to the same tiles and stacks; floating windows return to their size and place. An app that needs more room gets it on the right display. One that refuses does not hold up the others.
- **Closed windows:** if a window was closed and its app has a spare one, the nearest takes its place. A window that is only on another desktop is left there.
- **Options for each desk:** turn restoring off, or let DeskWisp open apps that are not running.

After a display change nothing is saved for ten seconds, so an arrangement made by macOS never replaces yours. After sleep, windows macOS shuffled go back too. Hidden apps keep their places. Full-screen apps, minimized windows and Stage Manager are left alone.

Desks are stored on this Mac only: app paths, positions, tile order, and window numbers that stop being used after you log out. Titles and contents are never read or saved. Setups made in earlier versions become desks at the first launch, if they recorded every display.

## Mouse and Spaces

- Command + Mouse 4 / 5: previous / next Space.
- Command + middle click: Mission Control.
- Mouse 4 / 5: Back / Forward via standard Command-[ / Command-] shortcuts.
- Each of these triggers can be changed to another supported action, Copy, Paste, or Leave unchanged.
- Existing macOS Space keyboard shortcuts can use the instant transition too.

Spaces switch on the display under your pointer. This is separate from the explicit monitor selected for layouts.

The proven Space gesture backend is unchanged. It uses private macOS interfaces and may require maintenance after system updates.

## Screenshots

DeskWisp no longer handles screenshots. The first launch after updating puts back the macOS capture settings saved when that feature was turned on, unless they have been changed since.

## Scrolling

The default **Smooth** preset is intended for notched wheels such as the Logitech G Pro Superlight. It blends successive wheel movements without restarting the velocity and increases travel for faster wheel turns. Delivery follows the target monitor’s display clock.

- **Precise:** shorter glide and less travel.
- **Smooth:** recommended starting point, with a longer glide.
- **Fast:** more travel for long pages.
- **Native:** ordinary macOS scrolling.
- Speed and Glide can be adjusted separately. Choosing **Smooth** again restores the recommended values.

Trackpads and continuous pixel-scrolling devices keep their native handling. Command/Control/Option wheel actions remain native. Clicking, typing, changing foreground apps, or leaving the original scroll region stops the tail. Small pointer movements within the region no longer stop it.

Mac Mouse Fix was used as a behaviour reference for cadence-based travel and velocity continuity. DeskWisp’s second-order distance follower and acceleration code are independently written; no Mac Mouse Fix source is included. The default is an approximation to the requested feel, not a claim of exact Mac Mouse Fix parity. Its gesture-based navigation, trackpad simulation, and device profiles are not included.

## Identity and design

The window-and-wisp mark is white on black. `Sources/TilingStyle.swift` draws it for the app icon and the menu bar; `Tools/make-icon.sh` redraws the app icon. The original concepts are in **Brand/**.

All 13 official public Emil Kowalski skills remain project-local in `.agents/skills`, with source and license information in Design/ and Licenses/. The interface uses native controls, restrained motion, black surfaces and one near-white accent. Colour is used only for status.

## Build and verification

Run `./build.sh` to compile and locally sign the app, and `./test.sh` for the Swift Testing suite. Pass a destination bundle path to `build.sh` to validate a candidate without replacing the running app. The build self-test creates gesture data without posting input. See VALIDATION.md for the current test results and live-test status.

GitHub Actions runs core tests and type-checks the native app on each pull request and update to `main`. Hosted checks do not replace live testing of macOS 27 Spaces, mouse feel, or window control. Build products stay in the ignored app bundle and `.build/` directory; the source, design assets, imported skills, and third-party notices are versioned.

Project workflow and the owner's standing authorization to complete routine PRs and merges are recorded in `AGENTS.md`.

Settings are stored locally under `local.andrew.deskwisp`. There is no network client, telemetry, key logging, or screenshot collection.
