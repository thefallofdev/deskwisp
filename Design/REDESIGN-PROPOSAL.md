# DeskWisp review and redesign proposal

22 December 2026, reviewed at 0.7.3 (build 18). The findings describe that version. Steps marked done below are in the app.

![What changes](Concepts/09-changes.png)

## Decided by the owner

- Daily tools: mouse, scrolling and Spaces; automatic tiling; Setups.
- One Mac that docks and undocks. Windows should return on docking, on every desktop, with no clicks.
- Start at login with tools on. The menu-bar panel is the main surface; the window is for settings.
- Remove Screenshots and use Quishot.
- Black only, one near-white accent, colour for status only, icon redrawn white on black.
- Remove No peek, Clean Space, the hover bar, activate on hover, the reserved edge and every window border.
- New tools wait until the core work is done.

## Code review

All of `Sources/` was read. The 152 tests pass and the app type-checks. DeskWisp is not installed on the review Mac, so scrolling, Spaces, tiling and docking were not live-tested. "Run" means reproduced or measured; "read" means found in the code only.

### Fix first

| # | Problem | Where | Evidence | Fix |
|---|---|---|---|---|
| 1 | A Setup refuses to restore once a remembered window has been closed and reopened, even if the app has exactly one window. | `LayoutRestoration.swift:39` | Run | Match by app, then nearest saved frame |
| 2 | After DeskWisp restarts, two windows of one app stop the Setup from restoring. | `LayoutRestoration.swift:42` | Run | Same |
| 3 | If macOS briefly times out the input tap, all tools stop until resumed by hand. | `InputController.swift:78` | Read | Re-enable the tap; run it on its own thread, not the main one shared with UI and tiling |
| 4 | One unconfirmed Space switch turns instant switching off until tools restart. | `SpaceSwitcher.swift:39` | Read | Retry on the next press; stop only after repeated failures |
| 5 | Mouse 4/5 send ⌘[ and ⌘] in every app. Code editors commonly use these to shift indentation. | `InputController.swift:186` | Read | Send only in browsers and Finder; elsewhere pass the real button |
| 6 | A click during an automatic reflow cancels it with no retry, leaving windows half placed. | `TilingController.swift:1113` | Read | Finish the reflow after mouse-up |
| 7 | Undo returns to the oldest recorded position, not the previous one, and turns tiling off. | `TilingAXWorker.swift:1067`, `TilingController.swift:232` | Read | Short step-by-step history; tiling stays on |

### Then

| # | Problem | Where | Evidence |
|---|---|---|---|
| 8 | The window opens taller than a 1440 × 900 laptop screen allows (870 pt content plus title bar, 870 pt available). | `main.swift:15` | Run |
| 9 | A quick Option-Tab tap can leave Tab View open, because the key is released before the scan ends. | `TilingController.swift:785` | Read |
| 10 | With tiling off, each window move or resize still causes full window scans. | `TilingController.swift` `windowEvent` | Read |
| 11 | The active-window border stays at the old position during a drag. | `TilingController.swift` `windowEvent` | Read |
| 12 | Opening Settings from the panel rebuilds the window and loses an unsaved setup name. | `main.swift` | Read |
| 13 | Ad hoc signing is why rebuilds can break the Device Control permission. | `build.sh:10` | Read |
| 14 | A two-second timer runs on the main thread all the time. | `AppModel.swift` | Read |
| 15 | About 300 lines are unused, or used only by tests. | several | Searched |

Possible, needs a live test: entering native full screen may mark a window as floating.

Measured and fine: shortcut lookup takes about 0.03 ms per key press.

## Features

**Keep:** scroll engine and Smooth defaults, instant Spaces, all four layouts, stacks, Focus, minimum-size fitting, floating apps. Tab View stays, with its bug fixed, unless a window switcher replaces it.

**Setups become Desks.** The tiler already keeps each desktop's order for each set of displays, but only in memory. Save that as it changes and use it when the same displays connect. Naming, guided capture and the restore button all go.

- Visible desktops are placed once the displays settle. Each other desktop is placed when it is next shown, because macOS only lists windows on visible desktops to other apps.
- A click or drag always wins over a restore.
- Arrangements made with tiling off need their frames saved too; this is new work.

![Restore on dock](Concepts/06-dock-restore.png)

**Remove**

| Feature | Why |
|---|---|
| Screenshots | Quishot covers it. About 600 lines and one permission go. The original macOS capture settings must be restored first. |
| Guided capture | Desks makes it unnecessary. |
| No peek, Clean Space | They hide and dim around tiles, and are not among the daily tools. |
| Hover bar, activate on hover | They react to pointer movement that was not a request. Shortcuts and the panel cover the same actions. |
| All window borders and styling, reserved edge | Settings that need choosing but add little. |

**Add:** start at login, automatic recovery, a Health section, step-by-step Undo with a shortcut, settings export and import, stable signing.

**Undecided**

1. Per-app mouse buttons: extends fix 5 and is the closest to daily use.
2. Window switcher: moves through windows rather than apps, and would replace Tab View.
3. Keep awake: one row in the panel.
4. Clipboard history: not recommended. It conflicts with the no-clipboard-collection rule.

![Ideas](Concepts/08-ideas.png)

## Design rules taken from xenap

1. Surfaces are true black. Depth comes from hairlines, never shadows or lighter panels.
2. One near-white accent marks the selected or primary thing. Green, amber, red and blue mean status only.
3. Shape carries meaning first, colour second.
4. Type is 11–14 pt with weight before size. Labels are sentence case. No slogans.
5. Rows are 26–30 pt with no boxes inside boxes. One filled button per screen at most.
6. Settings are grouped hairline lists. A note appears only when the label is not enough.
7. Motion is 100–180 ms, and never on Space switching, shortcuts or other repeated input.

| Page | Replaces |
|---|---|
| [Panel](Concepts/01-panel.png) | Menu-bar tiling menu |
| [Windows](Concepts/02-windows.png) | Window layouts, Tiling |
| [Desks](Concepts/03-desks.png) | Window layouts, Setups |
| [Mouse](Concepts/04-mouse.png) | Mouse buttons, Scrolling, Spaces |
| [General](Concepts/05-general.png) | General |
| [Identity](Concepts/07-identity.png) | Teal and cream identity |

App names and displays in the concepts are sample data.

## Build order

1. **Reliability (done in 0.7.4):** fixes 1–9 and stable signing. Moving input to its own thread waits for testing with a physical mouse.
2. **Desks:** save continuously, restore on dock. Needs a real dock and undock test.
3. **Removals:** the presentation extras and borders are done in 0.8.0. Screenshots (restoring macOS settings) and dead code remain.
4. **Redesign:** guided permission setup is done in 0.9.0, in the new look. Remaining: panel, four pages, icon, start at login, Health, export and import.
5. **New tools:** only those chosen.

Approval also means updating `AGENTS.md`: it currently rules out automatic startup without a request and automatic Setup restore, and it describes guided capture, screenshot handling and the teal identity as things to keep.
