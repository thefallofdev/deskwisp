# DeskWisp showcase screenshots

Thirty lossless PNGs, rendered at 2× directly from DeskWisp's native SwiftUI views on macOS 27. Layouts and the tiling menu show 0.8; Setups shows 0.7.1, with Float-new-window controls, guided desktop visits, verified coverage and captured-window counts. Screenshots shows the 0.7.3 combined destination and pointer-display behavior. The menu retains its 0.6 baseline and the mouse, scrolling and Spaces views retain 0.5. Window content is exported without a desktop, cursor or title bar.

These are native UI renders with isolated demo settings. “Active”, the saved desktop counts and capture progress are illustrative. The exporter does not start input handling, observe desktops, move windows, read saved preferences or request permission. No user window titles or document contents are read.

| Screen | Size | Dark | Light |
| --- | --- | --- | --- |
| Window layouts · 0.8 | 2120 × 1740 | [PNG](deskwisp-01-window-layouts-dark@2x.png) | [PNG](deskwisp-01-window-layouts-light@2x.png) |
| Window layouts, compact · 0.8 | 1880 × 1500 | [PNG](deskwisp-01-window-layouts-compact-dark@2x.png) | [PNG](deskwisp-01-window-layouts-compact-light@2x.png) |
| Setups · 0.7.1 | 2120 × 1740 | [PNG](deskwisp-06-window-setups-dark@2x.png) | [PNG](deskwisp-06-window-setups-light@2x.png) |
| Floating new windows · 0.8 | 2120 × 1740 | [PNG](deskwisp-13-floating-windows-dark@2x.png) | [PNG](deskwisp-13-floating-windows-light@2x.png) |
| Floating new windows, compact · 0.8 | 1880 × 1500 | [PNG](deskwisp-13-floating-windows-compact-dark@2x.png) | [PNG](deskwisp-13-floating-windows-compact-light@2x.png) |
| All-desktop setup · 0.7.1 | 2120 × 1740 | [PNG](deskwisp-14-all-desktop-setup-dark@2x.png) | [PNG](deskwisp-14-all-desktop-setup-light@2x.png) |
| All-desktop setup, compact · 0.7.1 | 1880 × 1500 | [PNG](deskwisp-14-all-desktop-setup-compact-dark@2x.png) | [PNG](deskwisp-14-all-desktop-setup-compact-light@2x.png) |
| Saved desktop details · 0.7.1 | 1680 × 2160 | [PNG](deskwisp-15-saved-desktops-dark@2x.png) | [PNG](deskwisp-15-saved-desktops-light@2x.png) |
| Capture progress · 0.7.1 | 2120 × 1740 | [PNG](deskwisp-16-setup-capture-dark@2x.png) | [PNG](deskwisp-16-setup-capture-light@2x.png) |
| Capture progress, compact · 0.7.1 | 1880 × 1500 | [PNG](deskwisp-16-setup-capture-compact-dark@2x.png) | [PNG](deskwisp-16-setup-capture-compact-light@2x.png) |
| Tiling menu · 0.8 | 680 × 1300 | [PNG](deskwisp-09-tiling-menu-dark@2x.png) | [PNG](deskwisp-09-tiling-menu-light@2x.png) |
| Mouse buttons · 0.5 | 2240 × 1520 | [PNG](deskwisp-02-mouse-buttons-dark@2x.png) | [PNG](deskwisp-02-mouse-buttons-light@2x.png) |
| Scrolling · 0.5 | 2240 × 1960 | [PNG](deskwisp-03-scrolling-dark@2x.png) | [PNG](deskwisp-03-scrolling-light@2x.png) |
| Instant Spaces · 0.5 | 2240 × 1520 | [PNG](deskwisp-04-instant-spaces-dark@2x.png) | [PNG](deskwisp-04-instant-spaces-light@2x.png) |
| Screenshots · 0.7.3 | 2120 × 1740 | [PNG](deskwisp-05-screenshots-dark@2x.png) | [PNG](deskwisp-05-screenshots-light@2x.png) |

For sharp presentation, display an image at half its pixel width or smaller: 1060 CSS pixels for the current layout and Setups views, 940 for the compact layout, and 340 for the menu. Start with Window layouts as the main image. Supply descriptive alt text when embedding them.

## Regenerate

From the repository root on a Mac with the Swift command-line tools and a logged-in graphical session:

```sh
./Tools/capture-showcase.sh .build/showcase/review
```

The current exporter produces 38 PNGs across nineteen states in light and dark. In addition to the states above, it renders compact Screenshots settings, the shortcut editor and measured first-open and short-screen menu viewports for visual QA. The latter simulate display geometry and do not certify live menu-bar anchoring. Current full-window exports use 1060 pt width, compact exports use 940 pt, and menu exports use 340 pt. Review the refreshed images before copying selected files here; the unrelated module images above have been preserved at their original dimensions.

An optional `DESKWISP_SHOWCASE_FILTER` environment variable selects a filename fragment, such as `01-window-layouts` or `09-tiling-menu`. With no output argument, the script writes directly to this directory.

The command compiles a standalone exporter under `.build/showcase/`; it does not rebuild, launch, replace, or re-sign `DeskWisp.app`. The fixture replaces the production app model and creates the tiling controller with monitoring disabled. The input controller, production app entry point, and Space switcher are excluded. App icons come from the installed macOS version, so their appearance may vary across systems.
