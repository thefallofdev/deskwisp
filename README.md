<p align="center">
  <img src="Brand/DeskWisp-icon.png" width="112" alt="DeskWisp icon">
</p>

<h1 align="center">DeskWisp</h1>

<p align="center">
  The Mac tools I kept wishing were built in: windows that arrange themselves,<br>
  a desk that puts itself back when you dock, instant Spaces and a mouse that feels right.
</p>

<p align="center">
  <img alt="macOS 27" src="https://img.shields.io/badge/macOS-27-111111?style=flat-square">
  <img alt="Apple silicon" src="https://img.shields.io/badge/Apple-silicon-111111?style=flat-square">
  <img alt="Written in Swift" src="https://img.shields.io/badge/Swift-native-111111?style=flat-square">
</p>

<p align="center">
  <a href="#install">Install</a> · <a href="docs/GUIDE.md">Guide</a> · <a href="Design/Screenshots/README.md">Screenshots</a>
</p>

<img src="Design/Screenshots/deskwisp-hero.png" alt="The DeskWisp Windows page with its menu-bar panel in front, both showing a map of two displays and their tiled windows.">

DeskWisp is one small native app that lives in the menu bar. It has no account and makes no network connections, and everything it remembers stays on your Mac.

## Windows that arrange themselves

Pick a layout for each display and DeskWisp keeps it as windows open and close. Grid, columns, rows, or one main window with the rest beside it.

- **Per display and per Space.** Each one keeps its own layout, window count and spacing, including portrait and ultrawide displays.
- **Drag to rearrange.** Hold ⌘ to swap two windows, or ⌘⌥ to stack them in one tile.
- **Focus** enlarges one window and puts it back. **Tab View** shows every visible window, grouped by display.
- **Undo** up to 20 moves with ⌃⌥U.

## Your desk, back when you dock

<p align="center">
  <img src="Design/Screenshots/deskwisp-02-desks@2x.png" width="66%" alt="The Desks page, with every desktop on three displays and the windows on each.">
  <img src="Design/Screenshots/deskwisp-06-panel-restoring@2x.png" width="31%" alt="The menu-bar panel putting windows back, one display at a time.">
</p>

Unplug a laptop and macOS piles every window onto one screen. DeskWisp remembers where your windows sit for each set of displays and puts them back when those displays connect again.

There is nothing to name or save. Desktops you can see go back first, and the others follow as you switch to them. If you drag a window during the restore, it stays where you put it.

## A mouse that feels right

<p align="center">
  <img src="Design/Screenshots/deskwisp-03-mouse@2x.png" width="80%" alt="The Mouse page, with button actions, scroll feel and Spaces settings.">
</p>

- **Instant Spaces.** ⌘ and the side buttons switch desktops with no slide animation. Your macOS Space shortcuts can do the same.
- **Smooth scrolling** for ordinary wheel mice, with Precise, Smooth and Fast presets. Trackpads are left alone.
- **Side buttons that work.** Back and Forward in browsers and Finder, or another action you choose.

## Install

You need a Mac with Apple silicon and macOS 27. Paste this into Terminal:

```sh
curl -fsSL https://raw.githubusercontent.com/thefallofdev/deskwisp/main/install.sh | zsh
```

The script downloads the [latest release](https://github.com/thefallofdev/deskwisp/releases/latest), checks it, puts DeskWisp in Applications and opens it. Run it again to update; your settings are kept.

**Allow it once.** DeskWisp needs Device Control to handle the mouse and move windows. It opens the right page in System Settings and shows you what to drag.

<p align="center">
  <img src="Design/Screenshots/deskwisp-setup-2-drag@2x.png" width="70%" alt="The permission guide: a card beside System Settings showing DeskWisp being dragged into the list.">
</p>

**Good to know**

- Use the command instead of downloading the zip in a browser. DeskWisp isn't notarized by Apple, so macOS blocks a copy downloaded that way.
- Quit other mouse apps, such as Mac Mouse Fix. DeskWisp waits while one is running.
- Instant Spaces uses private macOS interfaces, so a macOS update can break it. The normal switch still works if that happens.
- To remove DeskWisp, turn off **Start at login** in General, quit it, and move it to the Trash.

## Shortcuts

| Keys | Action |
| --- | --- |
| ⌃⌥T | Turn automatic tiling on or off |
| ⌃⌥R | Arrange the windows once |
| ⌃⌥ arrows | Swap with the window in that direction |
| ⌃⌥Return | Make this the main window |
| ⌃⌥Z | Focus |
| ⌃⌥F | Float or tile this window |
| ⌃⌥U | Undo |
| ⌥Tab | Tab View |

Every shortcut can be changed or turned off. The [guide](docs/GUIDE.md) covers the rest.

## Build it yourself

With the macOS 27 Command Line Tools:

```sh
git clone https://github.com/thefallofdev/deskwisp.git
cd deskwisp
./build.sh        # builds DeskWisp.app
./test.sh         # runs the tests
```

`Tools/simulate-desks.sh` runs the real window controller through docking, sleep and interruptions on a pretend Mac. More in the [guide](docs/GUIDE.md#building).

## Credits

- Instant Spaces is adapted from noswoosh by Max Mathys, with techniques from iss by joshuarli and [InstantSpaceSwitcher](https://github.com/jurplel/InstantSpaceSwitcher) by jurplel. Their licenses are in [Licenses](Licenses).
- The interface follows [Emil Kowalski’s design skills](https://github.com/emilkowalski/skills).
- Shoji inspired the tiling workflow and Mac Mouse Fix set the bar for scrolling. DeskWisp contains no code from either and isn’t affiliated with them.

## License

[MIT](LICENSE). Code adapted from other projects keeps its own license, listed in [Licenses](Licenses).
