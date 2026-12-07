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
macspace list                # name, captured time, app and window counts of every saved layout
macspace show <name>         # displays, apps and windows of one layout
macspace delete <name>       # delete one layout
macspace doctor              # check the permissions macspace needs
macspace --help              # also: macspace <command> --help
macspace --version
```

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

## Continuous integration

GitHub Actions (`.github/workflows/ci.yml`, one job named `ci` on `macos-15`) runs on pull requests.
It prints the toolchain, lints with `swift format`, checks that Core, CLI and TestSupport import no AppKit-family framework,
builds with a check for compiler warnings in our own code, runs the tests and smoke-tests `make install`.
Pull requests that only change Markdown or `docs/` skip it.