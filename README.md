# DeskWisp

A native macOS toolkit for mouse controls, instant Spaces, screenshot shortcuts, and reusable window layouts. Development preview 0.8.0, built for Apple Silicon and macOS 27.

Repository: [thefallofdev/deskwisp](https://github.com/thefallofdev/deskwisp) (private).

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="Design/Screenshots/deskwisp-01-window-layouts-dark@2x.png">
  <img alt="DeskWisp automatic tiling with Grid, Columns, Rows and Side, display preview, window capacity and focus actions." src="Design/Screenshots/deskwisp-01-window-layouts-light@2x.png" width="960">
</picture>

[Screenshot gallery](Design/Screenshots/README.md) · Native UI exports in light and dark mode, rendered at 2× with demo settings.

## Start

Install or update on any Apple silicon Mac with macOS 27:

```sh
zsh -c "$(gh api repos/thefallofdev/deskwisp/contents/install.sh -H 'Accept: application/vnd.github.raw')"
```

The repository is private, so the Mac needs the GitHub CLI once: `brew install gh && gh auth login`. The command installs the newest release in Applications (or your own `~/Applications` when the account is not an administrator), checks its checksum and signature, keeps your settings and opens it. `Tools/release.sh` publishes a new release from the merged `main` commit.

To build from source instead, run `./build.sh`, then open **DeskWisp.app** from this checkout; Spotlight may also list older builds and backups. On first launch it opens System Settings → Privacy & Security → **Device Control and Data Access** and shows you how to drag it into the list; it then restarts and turns its tools on. Turn off Mac Mouse Fix and quit SpaceSnap / SpaceSnap Next, then click **Start tools**. DeskWisp checks for competing controllers before starting. Closing the window keeps the tools in the menu bar; Pause or Quit restores ordinary input.

The app starts paused on each launch. Mouse and scrolling settings from SpaceSnap Next are imported on first use. The scrolling engine starts at the recommended Smooth preset; mouse mappings and scrolling direction are preserved. Existing apps and their settings remain intact.

`./build.sh` signs with an Apple Development or Developer ID identity when this Mac has one, so the Device Control grant can carry over to later builds. Moving from an ad hoc build needs one last refresh of the grant. Without an identity it signs ad hoc, and each rebuild can invalidate the grant. Choose a specific identity with `git config --local deskwisp.signingIdentity <hash>`. Public distribution still needs Developer ID signing and notarization.

Back and Forward are sent only to browsers, Finder and similar apps that use ⌘[ and ⌘] for history; other apps receive the normal mouse button. If macOS briefly interrupts mouse input, DeskWisp resumes by itself, and stops only after repeated interruptions. An unconfirmed Space change is retried on the next press; after three in a row, the normal macOS switch is used for 30 seconds.

## Window layouts: arrange automatically

The default **Tiling** page and menu-bar popover follow Shoji’s four-layout workflow. Choose a display, Grid / Columns / Rows / Side, a window capacity, the main window’s share and spacing. The preview responds immediately. While you adjust spacing, placements finish in order and then apply the latest value on the selected display, preserving app-to-tile assignments. Portrait and ultrawide displays adapt their geometry; settings are remembered per display, Space and orientation.

**Tile now** reflows the eligible windows on the visible desktops once. For ongoing arrangement, turn on **Automatic tiling** and start DeskWisp’s tools. **New windows → Join tiling** retains the original behavior. Choose **Float** to keep one-off windows at their native position, including an extra window from an app already tiled. Use **Windows & stacks → Add to tiling** to admit an individual window. Retiling, spacing edits and Space changes respect that choice. Closing or minimizing a managed window lets the remaining tiles reflow. A click during an automatic pass stops it, and the pass finishes when you release the button. **Undo** (**⌃⌥U**) goes back one move at a time, up to 20, and keeps tiling on; undoing the first pass on a desk returns to the untiled windows and pauses tiling. A window that joined with the undone move stays floating. Explicit Pause and Undo cancel queued moves. App launch remains paused and never moves windows by itself.

Float preserves the exact managed windows across a DeskWisp restart in the same login session. A replacement window or a restarted application does not inherit membership merely because its app name matches; use Add to tiling or explicitly open its saved Setup. The local session ledger validates the window ID, owner process, app path and owner launch date; no document titles or contents are read or saved.

Browser profile menus, extension popups, dialogs and sheets keep their native focus. Automatic reflow reacts to changes in eligible document windows; temporary popups and unchanged window scans do not raise the document window beneath them.

The window list lets you activate a stack member, make it primary, float a window, move it to the next display or exclude its app. Command-drag swaps windows; Command–Option-drag joins a stack. Text selection and ordinary app gestures never count as a window drag. A same-display titlebar drag returns to its tile; changing the primary split takes effect on release. Main-window size shortcuts and shared minimum-size fitting handle further adjustments.

**Focus** enlarges the active window. **Tab View** switches between visible windows grouped by display. DeskWisp draws nothing else over your apps: no borders, dimming or hover controls.

The menu-bar panel measures its size before opening and follows the monitor containing its icon. Its header stays reachable on short displays, with extra controls available by scrolling.

Learned application minimum sizes can be reviewed and forgotten. Windows that refuse a tile remain floating after the attempted transaction is rolled back.

**Setups** guide you through the normal desktops across connected monitors. macOS exposes Accessibility windows on visible desktops, so visit each desktop using your usual shortcuts while DeskWisp stages its windows. The settings panel stays available across desktops during the guide; automatic window movement and tiling shortcuts are suspended, while mouse and Spaces controls remain available. Nothing is saved until every desktop is verified. No window titles or documents are saved.

Keyboard settings record only while their control is focused. Defaults use **⌃⌥** plus arrows to swap, Return for primary, brackets for windows, backtick for stacks, Z for Focus, R to retile, U to undo and T to toggle tiling. **⌃⌥⌘1–5** changes capacity; **⌥Tab** opens Tab View. Each can change or turn off. Reserved Spaces, screenshots, duplicate bindings and enabled macOS shortcuts stay protected.

Window reads, observation and automatic moves run away from the input tap’s main run loop. Every placement checks exact visible window identities and known minimum sizes; cancellation is checked between application messages. The final preview has live coverage for tiling, stacks, focus, automatic window lifecycle changes and Undo on the owner’s Mac, and the user confirmed scrolling and Space shortcuts remain immediate. Broader app/device compatibility and physical docking still need verification.

DeskWisp independently implements this workflow and keeps its own identity. The [reference exploration and parity matrix](Design/SHOJI-REFERENCE.md) distinguishes documented Shoji behavior from DeskWisp’s implementation and remaining differences; this is not a claim of exact Shoji parity.

## Setups: save your tiled desk

1. Arrange your existing workspace on each monitor and desktop, then start DeskWisp’s tools. Hidden, minimized, full-screen, excluded and explicitly floated windows are left out.
2. Open **Setups**, enter a name and choose **Capture setup**, or choose **Capture all desktops** on an existing setup.
3. Visit each desktop on each connected monitor using your usual Spaces shortcuts. DeskWisp captures each desktop while visible and shows the verified count. It never switches desktops or rearranges windows during capture. Windows opened after the guide starts are excluded from this capture.
4. The setup is saved only after every desktop in that capture has been verified. **Cancel** discards the draft and keeps the previous setup unchanged. Moving a captured window, changing display/desktop topology, pausing tools or unreadable windows stops the pass safely. Old unavailable saved sections are retained.
5. Expand **Saved desktops** to inspect each monitor’s desktop, app and window counts. Older unverified records are labeled **Needs verification**, rather than treated as empty. App counts represent distinct apps; window counts include multiple windows from one app.
6. Choose **Open setup** to restore the saved sections on desktops currently visible across your monitors. To restore another desktop, visit it and open the setup again. Missing apps may launch; other windows remain floating. **Undo** restores visible window positions.

Capture intentionally includes eligible existing windows that were open when the guide started, including previously unadmitted windows on another desktop. New windows opened afterward do not join. Setups store app paths, verified desktop/display identities and normalized tile geometry; they do not reopen a particular note, browser tab or document. Remembered windows keep their places. If one was closed and reopened, or DeskWisp restarted, the same app’s window nearest to the saved position takes the place. Spare windows are left alone. Full-screen Spaces are excluded, and windows are never pulled across Spaces. Physical docking, desktop recreation and broader OS/app compatibility still require separate live coverage.

When displays reconnect, automatic tiling waits for their work areas to settle. It remembers the tile order for each display arrangement and restores managed windows as they become visible on their desktops. Windows opened with **Float** stay floating until you add them explicitly.

**Tiling** and **Setups** are the window-layout tabs. Saved setups open explicitly. Open a setup when you want to apply its saved layout to the currently visible desktops.

## Mouse and Spaces

- Command + Mouse 4 / 5: previous / next Space.
- Command + middle click: Mission Control.
- Mouse 4 / 5: Back / Forward via standard Command-[ / Command-] shortcuts.
- Each of these triggers can be changed to another supported action, Copy, Paste, or Leave unchanged.
- Existing macOS Space keyboard shortcuts can use the instant transition too.

Spaces switch on the display under your pointer. This is separate from the explicit monitor selected for layouts. The old decorative Previous / Ready to work / Next cards have been removed; they were never a live view of Spaces.

The proven Space gesture backend is unchanged. It uses private macOS interfaces and may require maintenance after system updates.

## Screenshots

Open **Screenshots** and choose **Use recommended setup**, then start tools:

- **⌘⇧4 — Region & window → Clipboard only.** Select a region, then paste with ⌘V. No screenshot file or floating thumbnail. Press Space after the shortcut to choose a window; Escape cancels.
- **⌘⇧3 — Full screen → File + thumbnail.** Place the pointer on the monitor you want to capture, then press the shortcut. Click the floating thumbnail to mark up that display’s capture, or let macOS save it to your screenshot folder. Choosing **Clipboard only** also follows the pointer.

Choose **Region & window → Clipboard + file + thumbnail** to copy and save the same selection automatically. When the DeskWisp thumbnail appears, you can paste the image or click the thumbnail to open the saved file in Preview. Closing the thumbnail keeps both outputs. Edits in Preview apply to the file.

For Apple’s editable thumbnail, choose **File + thumbnail**. To copy and save manually, click that thumbnail, finish editing, deselect any text or annotations, press **⌘C**, then click **Done**.

Each row has an independent destination and shortcut. Choose a number key (0–9) with ⇧⌘, ⌥⌘, or ⌃⌥. Duplicate shortcuts are rejected, and ⌘⇧5 is reserved for Apple's screenshot/recording toolbar. Choose combinations that are not used by your other apps. Extra modifiers are left unchanged. Window capture shares the region shortcut and destination.

Enabling this module backs up the native destination and thumbnail preferences, then enables file capture with thumbnails. Keep the system’s screenshot shortcuts enabled. macOS handles the image and clipboard. The combined region destination and full-screen capture on a multi-monitor desk use Apple’s screenshot utility. macOS may ask you to allow DeskWisp in **Privacy & Security → Screen & System Audio Recording**. Saving to a protected folder may also require folder access.

Turning **Manage screenshot shortcuts** off, pausing tools, or quitting removes the shortcut overrides; macOS file captures and thumbnails remain available. **Use macOS defaults** turns overrides off and restores file/thumbnail behavior, keeping your existing save folder and native keyboard bindings. **Restore settings from before DeskWisp** instead restores the exact destination and thumbnail values saved when you first enabled this module—including clipboard-only settings—and turns overrides off. This backup survives app restarts and includes macOS 27's separate still-image destination. The screen-recording destination and other native capture preferences are unchanged.

If you change the native destination or thumbnail preference elsewhere, the page offers **Repair file previews**. Screenshot controls start off on upgrade, and mouse/scroll settings keep their existing values.

## Scrolling

The default **Smooth** preset is intended for notched wheels such as the Logitech G Pro Superlight. It blends successive wheel movements without restarting the velocity and increases travel for faster wheel turns. Delivery follows the target monitor’s display clock.

- **Precise:** shorter glide and less travel.
- **Smooth:** recommended starting point, with a longer glide.
- **Fast:** more travel for long pages.
- Speed and Glide can be adjusted separately. **Reset to recommended** restores Smooth in one click.

Trackpads and continuous pixel-scrolling devices keep their native handling. Command/Control/Option wheel actions remain native. Clicking, typing, changing foreground apps, or leaving the original scroll region stops the tail. Small pointer movements within the region no longer stop it.

Mac Mouse Fix was used as a behaviour reference for cadence-based travel and velocity continuity. DeskWisp’s second-order distance follower and acceleration code are independently written; no Mac Mouse Fix source is included. The default is an approximation to the requested feel, not a claim of exact Mac Mouse Fix parity. Its gesture-based navigation, trackpad simulation, and device profiles are not included.

## Identity and design

The three original GPT Image concepts are in **Brand/**. The selected concept is **B — teal window and wisp**. Its refined app icon is installed in this build. The menu bar uses the system wind symbol for small-size legibility.

All 13 official public Emil Kowalski skills remain project-local in `.agents/skills`, with source and license information in Design/ and Licenses/. The interface uses native controls, restrained motion, and a teal accent.

## Build and verification

Run `./build.sh` to compile and locally sign the app, and `./test.sh` for the Swift Testing suite. Pass a destination bundle path to `build.sh` to validate a candidate without replacing the running app. The build self-test creates gesture data without posting input. See VALIDATION.md for the current test results and live-test status.

GitHub Actions runs core tests and type-checks the native app on each pull request and update to `main`. Hosted checks do not replace live testing of macOS 27 Spaces, mouse feel, or window control. Build products stay in the ignored app bundle and `.build/` directory; the source, design assets, imported skills, and third-party notices are versioned.

Project workflow and the owner's standing authorization to complete routine PRs and merges are recorded in `AGENTS.md`.

Settings are stored locally under `local.andrew.deskwisp`. There is no network client, telemetry, key logging, screenshot collection, or login item.
