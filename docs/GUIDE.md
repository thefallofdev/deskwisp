# DeskWisp guide

How each part behaves, in more detail than the [README](../README.md).

## Everyday use

DeskWisp lives in the menu bar. Closing its window keeps the tools running; **Pause everything** or **Quit** gives you ordinary mouse input again. It starts at login with its tools on, and automatic tiling resumes only if it was on. Turn login start off in **General**.

Every change saves as you make it. **General → Settings file** exports your settings as a backup or for another Mac. Desks are not included, because they belong to one Mac's displays.

DeskWisp waits while another app controls the mouse and resumes when that app quits. If macOS briefly interrupts mouse input, DeskWisp resumes by itself, and stops only after repeated interruptions.

## Windows

Click a display on the map, then choose Grid, Columns, Rows or Side, how many windows it holds, the main window's share and the spacing. Settings are kept per display, Space and orientation.

- **Retile** arranges the windows on the visible desktops once. **Automatic tiling** keeps them arranged.
- **New windows** join the layout, or stay floating if you prefer. Add a single window from **Windows here → Add to tiling**.
- **Undo** (⌃⌥U) goes back one move at a time, up to 20, and keeps tiling on. Undoing the first pass on a desktop returns to the untiled windows and pauses tiling.
- **⌘-drag** swaps two windows and **⌘⌥-drag** stacks them. A plain titlebar drag on the same display returns the window to its tile.
- **Windows here** lists the windows on the display. From there you can activate one, make it the main window, float it, move it to the next display or exclude its app.
- **Focus** enlarges the active window. **Tab View** switches between visible windows, grouped by display.

Some apps refuse to get smaller than a certain size. DeskWisp learns that size, fits the layout around it and leaves a window floating if it cannot fit. You can review and forget the learned sizes.

Menus, dialogs, sheets and browser popups are never tiled. Tiling pauses while Stage Manager is on.

### More shortcuts

⌃⌥[ and ⌃⌥] move between windows, ⌃⌥` moves through a stack, ⌃⌥= and ⌃⌥- resize, and ⌃⌥⌘1–5 sets how many windows a layout holds. Change or turn off any of them in **General → Edit shortcuts**. Shortcuts that macOS already uses are protected.

## Desks

A desk is where your windows sit for one set of connected displays: a docked desk, the laptop on its own, or another dock. DeskWisp keeps each one up to date while its tools are on, with or without automatic tiling.

- **When displays connect,** DeskWisp waits for them to settle and puts back the windows on visible desktops. macOS only lets apps move windows that are on screen, so every other desktop goes back when you switch to it. **Stop and leave as is** ends the restore.
- **You always win.** A click pauses the restore until you let go, and a window you drag stays where you put it.
- **Tiled windows** return to the same tiles and stacks. Floating windows return to their size and place.
- **Closed windows:** if a window was closed and its app has a spare one, the nearest takes its place.
- **For each desk** you can turn restoring off, or let DeskWisp open apps that are not running.

After a display change nothing is saved for ten seconds, so an arrangement made by macOS never replaces yours. After sleep, windows that macOS moved go back too. Full-screen apps, minimized windows and Stage Manager are left alone.

## Mouse, scrolling and Spaces

By default ⌘ with Mouse 4 or 5 switches Spaces, ⌘ with the middle button opens Mission Control, and Mouse 4 and 5 go back and forward. Each can do something else, or nothing.

Back and Forward are sent only to browsers, Finder and similar apps that use ⌘[ and ⌘] for history. Other apps get the normal button.

Spaces switch on the display under your pointer. If a switch cannot be confirmed three times in a row, DeskWisp uses the normal macOS switch for 30 seconds.

Scroll presets:

- **Smooth:** the recommended start, with a longer glide.
- **Precise:** a shorter glide and less travel.
- **Fast:** more travel for long pages.
- **Native:** ordinary macOS scrolling.

Clicking, typing or switching apps stops a glide. Trackpads and pixel-scrolling mice keep their own scrolling, and so do wheel actions with ⌘, ⌃ or ⌥.

## Privacy

There is no network code, analytics, key logging or screen capture. Settings and desks are stored on your Mac. Desks hold app paths, window positions and window numbers. Window titles and contents are never saved.

## Building

`./build.sh` compiles and signs `DeskWisp.app`; pass a path to build somewhere else. If the Mac has a signing certificate, such as Apple Development, macOS keeps the Device Control permission between builds. Without one, the build is signed ad hoc and macOS can ask again after each build. Choose an identity with `git config --local deskwisp.signingIdentity <hash>`.

- `./test.sh` runs the unit tests.
- `Tools/simulate-desks.sh` runs the real controller through docking, undocking, sleep and interruptions on a pretend Mac.
- `Tools/capture-showcase.sh`, `Tools/capture-setup.sh` and `Tools/make-hero.sh` redraw the pictures from demo data.
- `Tools/release.sh` publishes a release from `main`.

[VALIDATION.md](../VALIDATION.md) records what was tested for each version. [Design/DESIGN-SYSTEM.md](../Design/DESIGN-SYSTEM.md) explains the look.
