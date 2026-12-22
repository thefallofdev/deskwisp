# A quiet toolkit for daily work

The design applies principles from Emil Kowalski's public skill collection to a native AppKit/SwiftUI application. It is an original interface, not a copy of Linear, Vercel, Sonner, or a paid course.

## Foundations

| Element | Decision |
| --- | --- |
| Font | System font, 11–14 pt; weight before size |
| Navigation | 188 pt sidebar with four pages; immediate page changes |
| Surfaces | True black. Hairlines give structure, not shadows or lighter panels |
| Accent | One near-white, `#dedee4`, for the selected or primary thing |
| Colour | Status only: green working, amber needs you, blue in progress |
| Rows | 29 pt in the panel, 43 pt in settings; grouped hairline lists, no boxes inside boxes |
| Buttons | At most one filled button per screen |
| Words | Sentence case, no slogans; a note only when the label is not enough |
| Motion | 100–180 ms, never on Space switching, shortcuts or other repeated input |

Tokens and controls live in `Sources/TilingStyle.swift`. The notes below record earlier versions where they differ.

## Component patterns

- A page names its job, then gives one short explanation. No dashboard metrics or decorative activity charts.
- Setting rows group label, explanation, and control. Secondary detail stays beside the setting it explains.
- Mouse triggers are readable; actions are editable menus. Defaults reflect the user's real mappings.
- A setup is a saved value: name, application paths, occupied tiles, normalized geometry and desktop-specific settings under stable display and desktop identities. Coverage and window counts make its scope visible. It saves no documents or window contents.
- Window layouts open with four visual tiling families, an explicit display, capacity, proportions and spacing. Focus modes and automatic overflow controls follow; advanced appearance, exclusions and shortcuts live in disclosures. Setups is the only other segment; it captures and restores the current tiled desk.
- Slot contents adapt to compact rows; the preview responds directly to spacing and arrangement changes.
- The sidebar gives access to real modules only. General settings explain the actual permissions and current input conflicts.
- Menu-bar panels measure content before opening on the icon’s monitor, use a stable viewport and keep the header reachable when extra rows require scrolling. Transient app menus retain native focus; routine window scans never raise an unchanged document.
- The status line describes current state without storing what the user types or which document they read.
- Routine changes save locally immediately. Tile now is a one-shot action with Undo. Automatic tiling requires an explicit opt-in and active tools; Pause and Undo cancel queued work.

## Applied review

| Before | After | Why |
| --- | --- | --- |
| Single prototype settings stack | Dedicated mouse, scrolling, Spaces, layouts, and general pages | Each feature has a predictable home as the toolkit grows |
| Debugging switches mixed into normal setup | Compatibility code stays in the engine; daily controls lead | The user should not need implementation knowledge |
| Dense vertical content in short layout slots | Compact horizontal app labels | Four-slot and stacked layouts remain legible |
| Static layout preview spacing | Preview updates with the spacing slider | Feedback remains connected to the setting |
| Potential double handling by two utilities | Start check for Mac Mouse Fix and the old SpaceSnap | Prevents duplicated actions during migration |

## Sources

- [Official skills](https://github.com/emilkowalski/skills)
- [Emil's site](https://emilkowal.ski/)
- Imported public repository tree: `85e8e2363b713506e1d5b6e07a0eb2da66be1bc3`, retrieved September 16, 2026.
- All 13 skill directories, their supplementary files, the performance cheatsheet, and MIT licence are included. This does not claim to include unpublished work or paid course material.

## DeskWisp 0.3 refinement

| Before | After | Why |
| --- | --- | --- |
| Decorative Previous / Ready to work / Next cards | Straightforward controls and a display-under-pointer explanation | The cards looked like live Space information but were illustrative. |
| Three arrangements, manual app hunting | Seven visual choices, 2–6 slots, current-window detection | Start from the user's existing desk, including two windows left and one right. |
| Display name in a small footer picker | Number, name, workspace dimensions, spatial map, Identify displays | Make the target unambiguous even with identical monitors. |
| Apply and Undo scroll away | Persistent action bar | Keep the main actions available as the editor grows. |
| Simple ease-out on each wheel event | Velocity-continuous glide, cadence-based travel, display-linked delivery | Blend wheel turns and reduce effort across long documents. |

Chosen identity: concept B, teal window and wisp. Original GPT Image assets and generation prompts are in Brand/. The menu-bar wind symbol uses SF Symbols for legibility at small sizes.

## DeskWisp 0.7 workspace membership

- New windows can float independently of overflow. Explicit Add to tiling admits only the chosen window; app-wide exclusions remain separate.
- Setups guide desktop visits because AX enumeration is limited to visible Spaces. The panel follows across desktops during the guide, which stages verified captures and commits only after complete coverage. Updates preserve unavailable sections; Cancel or a failed inventory retains the previous setup.
- Open setup restores visible desktop sections explicitly and leaves other windows floating. The interface explains visiting another desktop before restoring its section.
