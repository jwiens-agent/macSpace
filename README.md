# macSpace

macSpace is a command-line tool for macOS that saves the position of your windows and puts them back later.
It is a Swift package. [SPEC.md](SPEC.md) says what it should do and [docs/PLAN.md](docs/PLAN.md) says how it is built.

Status: only the package skeleton and CI exist. The `macspace` binary answers `--help` and `--version` and nothing else yet.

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

## Continuous integration

GitHub Actions (`.github/workflows/ci.yml`, one job named `ci` on `macos-15`) runs on pull requests.
It prints the toolchain, lints with `swift format`, checks that Core, CLI and TestSupport import no AppKit-family framework,
builds with a check for compiler warnings in our own code, runs the tests and smoke-tests `make install`.
Pull requests that only change Markdown or `docs/` skip it.