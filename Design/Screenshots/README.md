# DeskWisp showcase screenshots

Sixteen lossless PNGs, rendered at 2× directly from DeskWisp's native SwiftUI views on macOS 27. The layout, compact layout and Setups images show DeskWisp 0.6.1; the unchanged menu images show 0.6. The eight images for other modules retain their 0.5 baseline. Use these in GitHub READMEs, portfolio pages, and presentations. Window content is exported without a desktop, cursor, title bar, or compression artifacts.

These are native UI showcase renders with an isolated demo model. The 0.6.1 layout fixture shows the Tiling and Setups tabs, a sample two-display configuration with Terminal, Calendar and Notes in three tiles, and a saved Daily desk setup. “Active” and the automatic tiling state are illustrative. The exporter does not start input handling, observe the desktop, move windows, read saved preferences, or request permission. No user window titles or document contents are read.

| Screen | Size | Dark | Light |
| --- | --- | --- | --- |
| Window layouts · 0.6.1 | 2120 × 1740 | [PNG](deskwisp-01-window-layouts-dark@2x.png) | [PNG](deskwisp-01-window-layouts-light@2x.png) |
| Window layouts, compact · 0.6.1 | 1880 × 1500 | [PNG](deskwisp-01-window-layouts-compact-dark@2x.png) | [PNG](deskwisp-01-window-layouts-compact-light@2x.png) |
| Setups · 0.6.1 | 2120 × 1740 | [PNG](deskwisp-06-window-setups-dark@2x.png) | [PNG](deskwisp-06-window-setups-light@2x.png) |
| Tiling menu · 0.6 | 680 × 1300 | [PNG](deskwisp-09-tiling-menu-dark@2x.png) | [PNG](deskwisp-09-tiling-menu-light@2x.png) |
| Mouse buttons · 0.5 | 2240 × 1520 | [PNG](deskwisp-02-mouse-buttons-dark@2x.png) | [PNG](deskwisp-02-mouse-buttons-light@2x.png) |
| Scrolling · 0.5 | 2240 × 1960 | [PNG](deskwisp-03-scrolling-dark@2x.png) | [PNG](deskwisp-03-scrolling-light@2x.png) |
| Instant Spaces · 0.5 | 2240 × 1520 | [PNG](deskwisp-04-instant-spaces-dark@2x.png) | [PNG](deskwisp-04-instant-spaces-light@2x.png) |
| Screenshots · 0.5 | 2240 × 2000 | [PNG](deskwisp-05-screenshots-dark@2x.png) | [PNG](deskwisp-05-screenshots-light@2x.png) |

For sharp presentation, display an image at half its pixel width or smaller: 1060 CSS pixels for the current layout and Setups views, 940 for the compact layout, and 340 for the menu. Start with Window layouts as the main image. Supply descriptive alt text when embedding them.

## Regenerate

From the repository root on a Mac with the Swift command-line tools and a logged-in graphical session:

```sh
./Tools/capture-showcase.sh .build/showcase/review
```

The current exporter produces 22 PNGs in the chosen directory: eleven states in light and dark. In addition to the states above, it renders the shortcut editor and measured first-open and short-screen menu viewports for visual QA. The latter simulate display geometry and do not certify live menu-bar anchoring. Current full-window exports use 1060 pt width, compact exports use 940 pt, and menu exports use 340 pt. Review the refreshed images before copying selected files here; the unrelated module images above have been preserved at their original dimensions.

An optional `DESKWISP_SHOWCASE_FILTER` environment variable selects a filename fragment, such as `01-window-layouts` or `09-tiling-menu`. With no output argument, the script writes directly to this directory.

The command compiles a standalone exporter under `.build/showcase/`; it does not rebuild, launch, replace, or re-sign `DeskWisp.app`. The fixture replaces the production app model and creates the tiling controller with monitoring disabled. The input controller, production app entry point, and Space switcher are excluded. App icons come from the installed macOS version, so their appearance may vary across systems.
