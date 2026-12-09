# macSpace

macSpace is a command-line tool for macOS that saves the position of your windows and puts them back later.
It is a Swift package. [SPEC.md](SPEC.md) says what it should do and [docs/PLAN.md](docs/PLAN.md) says how it is built.

Status: the command-line framework exists. `list`, `show`, `delete` and `doctor` work. `save`, `restore` and `export` are registered but print "not implemented yet" and exit 1 until they are built. The live macOS layer is not wired in yet, so `doctor` reports Accessibility as not granted.

## Requirements

- macOS 14 or newer
- Xcode 15 or newer, or a Swift 5.9 toolchain. `swift test` needs Xcode, because the Command Line Tools alone may lack XCTest.

## Build and Install

```sh
swift build                    # debug build
swift test                     # run the tests
make build                     # swift build -c release
make install                   # installs to ~/.local/bin/macspace (no sudo)
make uninstall
```

To install somewhere else, set `PREFIX`, for example `sudo make install PREFIX=/usr/local`.
If `~/.local/bin` is not on your `PATH`, add this line to `~/.zshrc`:

```sh
export PATH="$HOME/.local/bin:$PATH"
```

Check the install with `macspace --version`.

## Commands

```sh
macspace save <name> [--force]                      # save the current windows as a layout
macspace restore <name> [--dry-run] [--timeout <s>] # put the windows back as a layout describes
macspace list                # name, captured time, app and window counts of every saved layout
macspace show <name>         # displays, apps and windows of one layout
macspace delete <name>       # delete one layout
macspace doctor              # check the permissions macspace needs
macspace --help              # also: macspace <command> --help
macspace --version
```

- `save <name>` records the displays, the running apps and their windows (position, size, display, minimized, full screen, front-to-back order) and prints `Saved layout '<name>': A apps, W windows, D displays → <path>`. It needs Accessibility (exit 2). If the layout exists it stops with exit 1 and a hint; `--force` overwrites it. A snapshot that would not pass layout validation is reported as an error and nothing is written.
- `restore <name>` needs Accessibility (exit 2) and a readable layout (exit 3). It launches saved apps that are not running, waits for their windows, then moves each window to its saved frame, applies minimized, full-screen and hidden state, and restores the front-to-back order. It prints a summary and exits 0, or 4 if an app was not found, a window could not be matched or placed, or an operation failed.
  - `--dry-run` prints the plan (display mapping, each app's status, the numbered action list) and changes nothing: no launch, no window change. It exits 0. The real `restore` carries out exactly the planned actions.
  - `--timeout <seconds>` (a number above 0, default 20) is how long to wait for launched apps to show their windows. Anything else is a usage error (exit 1).
- `save` and `doctor` use the live macOS layer (T13): displays, running apps, window titles, positions, sizes, flags and stacking order are read from the real system. The write side that `restore` needs (moving windows, launching apps) arrives in T14, so a real `restore` does not move windows yet; `restore --dry-run` works. The step-by-step check for a real Mac is Checklist T13 in [docs/OWNER_GUIDE.md](docs/OWNER_GUIDE.md).
- `list` prints `No layouts saved.` for an empty store and shows a damaged or too-new file as `(invalid: <reason>)`.
- `doctor` checks Accessibility (needed to read and move windows), says Screen Recording is not required, and prints the Automation state for System Events (needed only for exported scripts and `--contents`). The permissions belong to the terminal app you run macspace from, not to `macspace`.
- Layouts are JSON files in `~/Library/Application Support/macSpace/layouts`. Setting `MACSPACE_LAYOUTS_DIR` uses another directory (a testing aid).
- Normal output goes to stdout. Errors go to stderr.

### Exit codes

| Code | Meaning |
|---|---|
| 0 | Success (also `--help`, `--version`, and a `restore --dry-run` that produced a plan) |
| 1 | Usage error (bad option, bad layout name), or an I/O error such as an unwritable file, a layout that already exists, or a layout that could not be deleted |
| 2 | Accessibility permission is missing (`save`, `restore`, `doctor`) |
| 3 | A layout was not found, cannot be read, is malformed, has a newer or unknown schema, or is invalid |
| 4 | `restore` could not do everything (an app not found, a window unmatched, or a window operation failed) |

## Permissions

- **Accessibility** is required for `save`, `restore` and `doctor`. It belongs to the terminal app you run macspace from (System Settings → Privacy & Security → Accessibility). Quit and reopen the terminal app after enabling it.
- **Screen Recording is not required.** Window titles come from Accessibility and the stacking order from window positions only.
- **Automation (System Events)** is only for exported scripts and later features. `doctor` reports its state.
- macspace never shows a permission prompt itself; it only checks and reports. See [docs/OWNER_GUIDE.md](docs/OWNER_GUIDE.md) for details and the Mac checklist.
- If the Mac reports a snapshot that is not a valid layout (for example no display, or an app with no bundle id and no path), `save` prints `cannot save: …` and exits 1 without writing anything.

## Export

```sh
macspace export <name>                                  # zsh script on stdout
macspace export <name> --format applescript             # AppleScript on stdout
macspace export <name> --output ~/work.zsh              # write a file (zsh files are made executable, 0755)
```

`export` turns a saved layout into a standalone script that needs only `zsh`, `open` and `osascript`, so it runs without macspace installed.
The default format is `zsh`; `--output` prints `Wrote <path>`. An unknown `--format` or an unwritable `--output` exits 1, a missing or invalid layout exits 3.
To try it without saving a layout, point `MACSPACE_LAYOUTS_DIR` at a directory of layout files, for example `MACSPACE_LAYOUTS_DIR=Tests/MacSpaceCoreTests/Fixtures/layouts/valid macspace export two-displays`.

What the script does: it launches every app with `open -g -b '<bundle id>'` (falling back to `open -g -a '<path>'`, and printing a message if both fail), waits for each app to show as many windows as were saved (one shared 20-second budget for the whole script, not per app),
then sets each window's position, size and position again through System Events, and finally the minimized, full-screen and hidden states.
Apps are addressed only by bundle identifier. Apps saved without a bundle identifier are launched but their windows are not placed. An app that fails to launch, or a window that never appears, can make the script wait the full 20 seconds before it places the rest. Every step is wrapped in `try`, so one failure does not stop the rest.
The `zsh` script embeds the AppleScript in a quoted heredoc; the AppleScript export is the same code plus the launch step.

Limitations (also written as a comment at the top of every script):

- No display remapping: the saved absolute frames are used as they are.
- Windows are matched by order per app, not by title.
- The app that runs the script (Terminal, or Script Editor) needs Accessibility and Automation (System Events) permission.
- Apps that are not installed are skipped.
- Apps saved without a bundle identifier are launched but their windows are not placed.
- Spaces are not handled.
- Minimized, full-screen and hidden states and the stacking order are best effort.

## Continuous integration

GitHub Actions (`.github/workflows/ci.yml`, one job named `ci` on `macos-15`) runs on pull requests.
It prints the toolchain, lints with `swift format`, checks that Core, CLI and TestSupport import no AppKit-family framework,
builds with a check for compiler warnings in our own code, runs the tests and smoke-tests `make install`.
Pull requests that only change Markdown or `docs/` skip it.