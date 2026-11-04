# DeskWisp

This is a native macOS productivity toolkit. The chosen product name is DeskWisp.

## GitHub workflow and standing authorization

The project owner explicitly authorized routine GitHub work on 16 September 2026: changes that need pull requests, merges, and related repository actions should be completed without prompting again.

- Carry requested work through implementation, appropriate verification, commit, push, pull request, and merge. Do not stop at a draft or ask for routine permission to create a branch, push commits, open/update a PR, resolve conflicts, fix CI, or merge a ready PR.
- Use a focused branch and PR for substantive changes after the initial repository import. Keep the title and description about the final change, with relevant validation. Documentation-only changes can stay lightweight.
- Before merging, review the final diff, run checks appropriate to the change, and wait for required GitHub checks. Fix failures within the requested scope. Respect branch rules and required reviews; do not bypass protections or force-push the default branch to manufacture a successful merge.
- Prefer squash merges, delete the merged task branch when safe, and synchronize the local default branch. Preserve unrelated user changes and work on other branches.
- Ask only for a real blocker such as an authentication action the user must perform, an unresolved product decision, or a destructive action outside the requested scope. Routine PR and merge steps already have authorization.
- Report the completed result with the PR or commit link and any material remaining limitation. Do not claim a merge or passing check until verified.
- Keep the repository private unless the user requests a visibility change. Do not commit credentials, signing keys, local authentication state, personal documents, screen recordings, app bundles, or build caches.
- GitHub CLI authentication uses the official device-code flow. Keep its credentials in the normal secure credential store, never in repository files or remote URLs.
- If `gh` is not on PATH, check `git config --local --get deskwisp.githubCli` for this checkout's configured CLI path. Keep machine-specific paths in local Git configuration, not versioned files.

## Verified baseline

- DeskWisp 0.3 is user-verified on macOS 27 with a Logitech G Pro Superlight: Smooth scrolling feels good and Command + Mouse 4/5 still switches Spaces instantly.
- DeskWisp 0.5's corrected screenshot setup is user-verified: ⌘⇧4 copies without a file/thumbnail; ⌘⇧3 keeps files and the editable thumbnail. Native preference backup and restore were live-tested, including macOS 27's separate screenshot destination.
- The selected identity is the teal window-and-wisp concept in `Brand/`; retain the recommended Smooth defaults unless a requested change calls for retuning.
- Layout detection, exact alignment, and Undo were live-tested with Terminal above Calendar on the left and Notes on the right. The chosen display is explicit and saved per layout.
- DeskWisp 0.6's final build was live-tested on 4 November 2026: Finder/Royal TSX tiling, Focus, stack cycling, Chrome/TextEdit automatic open/close reflow across visible displays, presentation toggles and Undo. The user confirmed scrolling and Command + Mouse 4/5 still work immediately. Keep physical docking and untested advanced interactions separate; see `VALIDATION.md` for exact scope.
- DeskWisp 0.6.1 was restarted unchanged after its existing Device Control grant was refreshed on 4 November 2026. Tools and automatic tiling resumed, Royal TSX tiled on the current display-2 Space, and the user confirmed wheel scrolling and Command + Mouse 4/5 still work immediately. The current Space’s Grid settings and the other Space’s Side settings remain separate; no windows were pulled across Spaces.
- DeskWisp 0.6.2’s popup fixes are user-verified on 4 November 2026: the menu-bar panel opens fully on the affected monitor, Chrome’s profile menu stays open with automatic tiling active, and wheel scrolling / Command + Mouse 4/5 remain immediate. The final unchanged build also passed a live temporary Chrome window-open/close reflow check, 80 local tests and hosted app/core/showcase checks. See `VALIDATION.md` for exact scope and executable hash.
- Keep this validation history accurate. Automated geometry tests do not replace physical scrolling, input responsiveness, or live window checks when those behaviours change.

## Product rules

- Preserve instant Space switching and immediate input. No animation, debounce, or cosmetic delay on frequently repeated shortcuts.
- Start with the user's mouse mappings, wheel scrolling, Spaces, and reusable window layouts. Add other modules only in response to an actual user need.
- Mouse controls are our own implementation. Do not copy Mac Mouse Fix code, assets, branding, or licensed dependencies. It is a behaviour reference.
- Keep the known-working app in the sibling `SpaceSnap` and `SpaceSnap-Next` directories intact unless the user asks to replace it.
- Test compiled changes before requesting macOS permission. Ad hoc rebuilding can invalidate the saved grant, so consolidate builds.
- Avoid rebuilding the running app for documentation or repository-only changes. Validate candidate code separately before replacing the user's active bundle.
- Fail open for ordinary input. Never capture primary buttons. Tag generated events. Cancel scroll tails on direct input and context changes.
- Keep settings and action handling local. No analytics, cloud services, key logs, clipboard collection, or automatic startup without a requested feature.
- Screenshot shortcuts dispatch native macOS actions; DeskWisp must not inspect or retain the resulting images. Preserve the native destination/thumbnail backup, exact modifier matching, separate per-capture destinations, duplicate/reserved-shortcut checks, and the normal ⌘⇧5 toolbar. macOS 27's `target-screenshot` overrides the older `target`; read/write/restore both and notify SystemUIServer after explicit setup/reset. Do not change `target-screenrecording` or the save folder. App launch and polling only read native capture preferences; launch may migrate DeskWisp's own saved backup.
- Window layouts must preflight every slot, respect each app's minimum size, and provide Undo. Do not silently move an unrelated window from another Space.
- Temporary menus, dialogs, sheets and browser profile/extension bubbles are not tiles. No-change automatic observations must not move or raise underlying document windows. Unknown lifecycle notifications may request a read-only membership check; cached-window cleanup must not discard close notifications. Keep forced Space/display reflow queued while an old transaction unwinds. Menu-bar panels must measure and bound their viewport on the anchor monitor before opening.
- Tiling and Setups are the only window-layout workflows as of 0.6.1. The legacy Saved layouts and One window editors and saved-layout reconnect automation are retired; retain their old local preferences without applying them. Setups restore explicitly across connected monitors' visible desktops. Keep stable display identities, bounded retries, exact remembered window matching, cancellation on Pause/Undo/manual movement, and ambiguity checks. Do not automatically open Setups or apply retired saved layouts on launch or display reconnect. Explicitly enabled automatic tiling may still reflow visible windows when displays change, while tools are active.

## Design skills

All 13 public skills from https://github.com/emilkowalski/skills are in `.agents/skills`, together with their reference files. Read the relevant skill before applying it:

- `emil-design-eng` for UI hierarchy, restraint, components, and motion decisions.
- `apple-design` for feedback, platform conventions, accessibility, and materials.
- `write-swift` for native code and maintainability. Verify beta SDK and compiler capabilities rather than assuming the skill's stated version.
- Motion and review skills when changing animations; follow their declared triggers.
- Web, Expo, mobile, library selection, and prototype skills only when the task calls for that platform/workflow. Do not add web libraries to this native app just because they appear in a skill.

The native interpretation is documented in `Design/DESIGN-SYSTEM.md`. Imported skills become discoverable on a subsequent agent turn when this directory is used as the project; they can also be read explicitly.

## Build and verify

- `./build.sh` compiles and ad hoc signs `DeskWisp.app`; its self-test creates gesture data but posts no input.
- `./test.sh` runs Swift Testing for exact modifier matching, scroll conservation/cancellation, layout geometry and saved settings. It supplies missing testing paths for macOS 27 beta Command Line Tools.
- Test outputs belong in the ignored project-local `.build/` directory. GitHub Actions runs core tests and type-checks the complete native app; live macOS 27 checks remain separate.
- Inspect the actual native UI in both ordinary and compact layout states after UI changes.
- Live mouse, scroll and window tests need the GUI app's Device Control permission. A shell-launched permission check is not a reliable indication of the GUI app's grant.
- After the user refreshes an existing Device Control grant, restart the unchanged GUI app and start tools before treating unresponsive controls as a code regression. On macOS 27, DeskWisp 0.4 reported Active but needed that restart before physical mouse controls worked. Verify with real input; Active alone is insufficient. Avoid another rebuild or permission refresh when the restart resolves it.
- Public distribution requires a stable Apple signing identity, notarization, updater decisions, and more device/OS testing. Private Space APIs make App Store distribution unsuitable without a separate supported feature set.
