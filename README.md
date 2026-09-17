# DeskWisp

A native macOS toolkit for mouse controls, instant Spaces, screenshot shortcuts, and reusable window layouts. Development preview 0.5, built for Apple Silicon and macOS 27.

Repository: [thefallofdev/deskwisp](https://github.com/thefallofdev/deskwisp) (private).

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="Design/Screenshots/deskwisp-01-window-layouts-dark@2x.png">
  <img alt="DeskWisp window layouts: Terminal and Calendar stacked on the left, Notes on the right, with an explicit target display." src="Design/Screenshots/deskwisp-01-window-layouts-light@2x.png" width="960">
</picture>

[Screenshot gallery](Design/Screenshots/README.md) · Ten native UI exports in light and dark mode, rendered at 2× with demo settings.

## Start

Open **DeskWisp.app**. Enable it in System Settings → Privacy & Security → **Device Control and Data Access**. Turn off Mac Mouse Fix and quit SpaceSnap / SpaceSnap Next, then click **Start tools**. DeskWisp checks for competing controllers before starting. Closing the window keeps the tools in the menu bar; Pause or Quit restores ordinary input.

The app starts paused on each launch. Settings and layouts from SpaceSnap Next are imported on first use. The new scrolling engine starts at the recommended Smooth preset; mouse mappings and scrolling direction are preserved. Existing apps and their settings remain intact.

This build is locally signed. Rebuilding can invalidate its macOS permission entry. Public distribution will need stable Apple signing and notarization.

## Layouts: start from your current desk

1. Under **Apply to**, choose a monitor. Its number, name, workspace dimensions, and position appear together. **Identify displays** shows the corresponding number on each physical monitor.
2. Click **Use current windows**. DeskWisp reads visible, resizable window positions on that display’s current Space, suggests the closest arrangement, and fills its slots. It excludes its own window, full-screen windows, minimized windows, and mostly covered windows. No windows move at this stage.
3. Review the preview, change the arrangement or proportions if needed, then click **Move & align**. The assigned windows can be on any connected monitor's visible desktop; DeskWisp gathers them onto the selected display and fits them to the saved slots. **Undo** restores their previous positions, including their original monitors.

**Focus right** gives you two stacked windows on the left and one full-height window on the right when using three slots. Other choices are Focus left, Focus top, Focus bottom, Columns, Rows, and Grid. Layouts support 2–6 windows, adjustable gaps, and adjustable focus proportions. The selected monitor is saved with each layout using its persistent display identity.

Current-window detection records the specific windows for this session, so two windows from the same app can occupy different slots. After relaunch, a saved layout with several candidate windows from one app asks you to detect them again rather than choosing arbitrarily. Detection creates a saved “Current desk” layout; rename it if useful.

For manual assignment, expand **Assign apps yourself** and drag an app into a slot, or click a slot to choose it. Right-click a slot to clear it. **Open assigned apps** opens the apps; **Move & align** moves their eligible windows. The menu bar also offers **Move & align current layout**.

The destination is the chosen display's current Space. Source windows must be on currently visible desktops. Hidden, minimized, full-screen windows and windows on other Spaces are excluded. Each app's minimum size still applies; DeskWisp reports when it prevents exact spacing. A disconnected saved monitor keeps its identity; the app does not silently target another one.

## Return to your desk after docking

Select your saved layout and its destination monitor, then enable **Restore when display reconnects**. While DeskWisp's tools are active, reconnecting that monitor restores the assigned windows even if undocking moved them onto the laptop screen. The setting is saved with the layout and starts off for existing layouts. The last selected layout is remembered across launches.

DeskWisp waits for the display arrangement to settle for two seconds, then restores once. Temporarily unavailable windows get a bounded retry period of up to twelve seconds. Resolution changes and monitor renumbering alone do not trigger a restore. Pause, Undo, and a manual **Move & align** cancel pending automatic work. Launching DeskWisp or clicking Start tools does not move windows by itself.

One automatic layout can be selected per display. Enabling another for that display replaces the previous selection. If enabled layouts on connected displays share assigned apps, automatic restoration reports the conflict instead of moving the same windows back and forth. When multiple windows belong to an app, detect the intended windows first with **Use current windows**; DeskWisp will not guess. Reconnecting does not launch closed apps or switch Spaces.

Leave the reconnect toggle off for manual control. **Move & align** works whenever the selected monitor is connected, regardless of the toggle or whether the mouse tools are paused.

## Mouse and Spaces

- Command + Mouse 4 / 5: previous / next Space.
- Command + middle click: Mission Control.
- Mouse 4 / 5: Back / Forward via standard Command-[ / Command-] shortcuts.
- Each of these triggers can be changed to another supported action, Copy, Paste, or Leave unchanged.
- Existing macOS Space keyboard shortcuts can use the instant transition too.

Spaces switch on the display under your pointer. This is separate from the explicit monitor selected for layouts. The old decorative Previous / Ready to work / Next cards have been removed; they were never a live view of Spaces.

The proven Space gesture backend is unchanged. It uses private macOS interfaces and may require maintenance after system updates.

## Screenshots: copy a region, edit a full screen

Open **Screenshots** and choose **Use recommended setup**, then start tools:

- **⌘⇧4 — Region & window → Clipboard only.** Select a region, then paste with ⌘V. No screenshot file or floating thumbnail. Press Space after the shortcut to choose a window; Escape cancels.
- **⌘⇧3 — Full screen → File + thumbnail.** Click the floating thumbnail to mark up the capture, or let macOS save it to your existing screenshot folder. On multiple monitors this uses macOS's normal full-screen capture behavior.

Each row has an independent destination and shortcut. Choose a number key (0–9) with ⇧⌘, ⌥⌘, or ⌃⌥. Duplicate shortcuts are rejected, and ⌘⇧5 is reserved for Apple's screenshot/recording toolbar. Choose combinations that are not used by your other apps. Extra modifiers are left unchanged. Window capture shares the region shortcut and destination.

Enabling this module saves the existing native destination and thumbnail preferences, then sets macOS to file captures with thumbnails. DeskWisp routes only your configured shortcuts to the native file or clipboard action; it does not capture, retain, inspect, or upload image data. The system's screenshot shortcuts must remain enabled. No additional Screen Recording permission is requested by DeskWisp.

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
