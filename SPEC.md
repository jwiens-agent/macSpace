# macSpace — Specification (v1)

macSpace (mac + workspace) saves the current desktop layout of a Mac — which applications are running and where their windows are — and restores it later.

## Problem

Setting up a working layout (apps open, windows sized and placed across several monitors) takes time and gets lost on logout, restart or when monitors are unplugged. macOS has no built-in way to save a named layout and bring it back.

## Users

- Primary: the owner, a single macOS user with one or more monitors, comfortable with the command line.
- The repository is public; other users may build it from source. No support commitments.

## Goals

1. Capture a snapshot ("layout") of all running windowed applications on all monitors: each app and each of its standard windows with position, size, monitor and window state.
2. Restore a saved layout: launch apps that are not running and move/resize their windows to the saved frames.
3. Export a layout as a standalone script that does the same without macSpace installed (best effort).
4. Behave sensibly when the monitor setup at restore time differs from the one at capture time.
5. Optionally restore window contents (URLs, folders, working directories) for a small set of supported apps.

## Product decisions (approved by owner)

- Form factor: command-line tool `macspace` for v1. A menu bar app is a possible v2 (out of scope here).
- Storage: layouts are JSON files that macSpace itself restores; a standalone script can be exported from a layout.
- State restored: running apps, window frame (position and size), monitor, minimized and native full-screen state. Window contents are an optional add-on for named apps only (see Goal 5), delivered after the core.
- Monitor changes: windows from a missing monitor are moved onto a connected monitor, scaled to the equivalent relative position and size, and clamped to the visible area.
- Platform: Swift, macOS 14 (Sonoma) or later, built from source. No code signing or notarization.
- Spaces (macOS virtual desktops in Mission Control) are not handled; see Out of scope.

## Functional requirements

### CLI

- `macspace save <name>` — capture the current layout and store it under `<name>`. Refuses to overwrite an existing layout unless `--force` is given.
- `macspace restore <name>` — restore the named layout. Option `--dry-run` prints the planned actions without performing them. Option `--timeout <seconds>` (default 20) bounds how long it waits for launched apps to show windows.
- `macspace list` — list saved layouts with capture date, app count and window count.
- `macspace show <name>` — print a human-readable summary of a layout (displays, apps, windows with frames).
- `macspace delete <name>` — delete a layout.
- `macspace export <name> [--format zsh|applescript] [--output <path>]` — write a standalone script (default zsh, using `open` and `osascript`) that launches the apps and positions their windows.
- `macspace doctor` — report whether the required macOS permissions are granted and how to grant them.
- `--help` on every command; `--version`.
- Exit codes: 0 success, 1 usage error, 2 missing permission, 3 layout not found or invalid, 4 restore completed with some windows not placed.

### Capture

- Includes regular GUI applications (activation policy "regular"); excludes background agents, menu bar extras and the Dock. The terminal app running macSpace is captured like any other app.
- For each app: display name, bundle identifier, bundle path, hidden state.
- For each standard window: title (may be empty), frame in global screen coordinates, the display it is mostly on, frame relative to that display, minimized state, native full-screen state, and front-to-back order.
- For each connected display: stable identifier (UUID), name, frame, visible frame, scale factor, and which one is main.
- Windows on Spaces other than the current one are captured if the system reports them, and are restored onto the current Space.
- Layout file includes a schema version, macSpace version and capture timestamp.

### Storage

- Layouts are stored as `~/Library/Application Support/macSpace/layouts/<name>.json`.
- Names are restricted to letters, digits, `-`, `_` and `.` (no path separators).
- Unknown or newer schema versions are rejected with a clear message (exit 3).

### Restore

- Launch each app in the layout that is not running (by bundle identifier, falling back to bundle path). Apps that cannot be found are reported and skipped.
- Wait (bounded by `--timeout`) for each app's windows to appear.
- Match saved windows to live windows: first by exact title, then by order among the remaining windows of the same app. macSpace does not create new windows; saved windows with no match are reported.
- Map each window's display: same display UUID if connected; otherwise same display name; otherwise the main display. When a window moves to a different display, its frame is scaled proportionally to the new display's visible frame and clamped so it is fully on-screen.
- Set position and size, then minimized / full-screen state. Unhide apps that were visible at capture; hide apps that were hidden.
- Best effort: restore front-to-back order.
- Apps that are running but not in the layout are left alone (never quit or moved).
- Print a summary: windows placed, windows not matched, apps not found, permission problems.

### Export

- The exported script must run on macOS 14+ with only built-in tools (`zsh`, `open`, `osascript`).
- It uses the absolute frames captured (no display remapping) and positions windows by order per app via System Events. Limitations are written as a comment at the top of the script.

### Window contents (optional add-on, delivered last)

- Per-app adapters that capture and restore window contents for a small set of apps. Candidates: Finder (folder paths), Safari and Google Chrome (tab URLs per window), Terminal (working directory per window). The final list is an open question.
- Adapters are opt-in per save (`--contents`), need macOS Automation permission for each app, and failure of an adapter must never break the core restore.

## Permissions

- Accessibility permission is required to read and move windows. `doctor`, `save` and `restore` detect a missing permission and exit with code 2 and instructions.
- The design should avoid needing Screen Recording permission if window titles can be read through Accessibility. If it is needed, `doctor` reports it.
- Automation permission is needed only for content adapters and for exported scripts.

## Acceptance criteria

1. `swift build` and `swift test` pass on GitHub Actions macOS runners for every pull request.
2. Core logic (layout model and JSON encoding, schema validation, name validation, window matching, display mapping and frame scaling/clamping, restore planning, script generation) is separated from macOS system calls behind interfaces and covered by unit tests using fakes, so it runs in CI without any permissions.
3. Layout JSON round-trips without loss; invalid or newer-schema files are rejected with exit code 3.
4. Display mapping: unit tests cover same display, display missing (proportional scaling to a remaining display), different resolutions, and clamping of off-screen frames.
5. Window matching: unit tests cover title match, order fallback, extra live windows (ignored) and missing windows (reported).
6. `restore --dry-run` prints the same plan the real restore would execute.
7. `export` produces a syntactically valid zsh script (checked in CI with `zsh -n`) and AppleScript (checked with `osacompile` on macOS CI).
8. All commands, options and exit codes behave as listed above (tested at the CLI layer with fakes where practical).
9. Owner manual check on a real Mac, using a written checklist provided with each relevant task: save a layout with at least 3 apps across 2 monitors, quit the apps, restore, and see windows return to their frames; repeat with one monitor unplugged and see windows moved onto the remaining one.
10. README documents build, install, permissions, commands and known limitations.

## Constraints

- The team develops in a Linux sandbox without macOS. Builds and tests run only on GitHub Actions macOS runners; real window behaviour is verified manually by the owner. Plans should keep the system-call layer thin and the testable core large.
- The repository is public, so GitHub Actions minutes are not limited; macOS runners may be used freely.
- No third-party dependencies unless clearly justified in the plan (Swift Argument Parser is acceptable).
- No network access at runtime, no telemetry.

## Out of scope (v1)

- Spaces (virtual desktops): assigning windows to particular Spaces.
- Menu bar or other GUI app.
- Code signing, notarization, Homebrew or other packaging.
- Creating new windows for apps that open fewer windows than saved.
- Quitting or closing apps and windows not in the layout.
- Restoring app contents beyond the named content adapters (documents, unsaved state, scroll positions).
- Stage Manager groupings, automatic restore at login, scheduled snapshots, sync between machines.
- Platforms other than macOS.

## Open questions

1. Which apps get content adapters (candidates: Finder, Safari, Google Chrome, Terminal)? To be confirmed before the add-on phase is planned in detail.
2. Install method: `swift build -c release` plus a copy to a directory on PATH (for example via a `make install` target) — the architect proposes, the owner confirms in the plan.
