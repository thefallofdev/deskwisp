# DeskWisp showcase screenshots

Ten lossless PNGs, rendered at 2× directly from DeskWisp 0.5's native SwiftUI views on macOS 27. Use them in GitHub READMEs, portfolio pages, and presentations. The window content is exported without a desktop, cursor, title bar, or compression artifacts.

These are native UI showcase renders with an isolated demo model, rather than live desktop captures. The model shows the recommended mouse/scroll settings, a sample two-display setup, and Terminal above Calendar with Notes on the right. “Active” is illustrative; the renderer cannot control input or move windows. No user settings, window titles, or document contents are read.

| Screen | Size | Dark | Light |
| --- | --- | --- | --- |
| Window layouts | 2240 × 2240 | [PNG](deskwisp-01-window-layouts-dark@2x.png) | [PNG](deskwisp-01-window-layouts-light@2x.png) |
| Mouse buttons | 2240 × 1520 | [PNG](deskwisp-02-mouse-buttons-dark@2x.png) | [PNG](deskwisp-02-mouse-buttons-light@2x.png) |
| Scrolling | 2240 × 1960 | [PNG](deskwisp-03-scrolling-dark@2x.png) | [PNG](deskwisp-03-scrolling-light@2x.png) |
| Instant Spaces | 2240 × 1520 | [PNG](deskwisp-04-instant-spaces-dark@2x.png) | [PNG](deskwisp-04-instant-spaces-light@2x.png) |
| Screenshots | 2240 × 2000 | [PNG](deskwisp-05-screenshots-dark@2x.png) | [PNG](deskwisp-05-screenshots-light@2x.png) |

For sharp presentation, display the images at half their pixel width (1120 CSS pixels) or smaller. Start with Window layouts as the main image, then use Scrolling and Mouse buttons for feature sections. Supply descriptive alt text when embedding them.

## Regenerate

From the repository root on a Mac with the Swift command-line tools and a logged-in graphical session:

```sh
./Tools/capture-showcase.sh
```

An optional first argument selects another output directory. The command compiles a standalone exporter under `.build/showcase/`; it does not rebuild, launch, replace, or re-sign `DeskWisp.app`. Its fixture replaces the production model, and the input controller and Space switcher are excluded. App icons come from the installed macOS version, so their appearance may vary across systems. Visually review refreshed exports before publishing them.
