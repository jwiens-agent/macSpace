# T12 owner guide: Export (zsh and AppleScript)

## What changed and why

`macspace export <name>` now works. It turns a saved layout into a standalone script that launches the apps and puts their windows back at the saved positions. It needs only `zsh`, `open` and `osascript`, so you can run it on a Mac that does not have macspace.

There are two formats: `zsh` (the default) and `applescript`. They share the same window-placing code. Apps are found by bundle identifier through System Events, never by `tell application "Name"` and never by process name. That is what lets GitHub's build machine compile the scripts even though those apps are not installed there. Apps saved without a bundle identifier are launched but their windows are not placed. For such an app the script writes a `log` line saying so. Waiting for windows is one shared 20-second budget for the whole script, not per app: an app that fails to launch, or a window that never appears, can make the script wait the full 20 seconds before it places the rest.

CI now also checks every valid fixture layout: the zsh script must pass `zsh -n` and the AppleScript must compile with `osacompile` (new CI step 9, `scripts/check-export.sh`).

## Try it on your Mac

Needs a Mac with Xcode. You do not need Accessibility permission to export, and this check does not move any windows.

```sh
git fetch origin && git checkout feat/t12-export
swift build
export MACSPACE_LAYOUTS_DIR="$PWD/Tests/MacSpaceCoreTests/Fixtures/layouts/valid"
.build/debug/macspace list
```

1. `.build/debug/macspace export two-displays` prints a zsh script. Expect it to start with `#!/bin/zsh`, then a comment header with the layout name, the capture date and seven limitations, then `open -g -b '…'` lines and an `osascript <<'MACSPACE_APPLESCRIPT'` block.
2. `.build/debug/macspace export two-displays --format applescript` prints the AppleScript. Expect `do shell script "/usr/bin/open -g -b "` lines and `tell application "System Events"` blocks, and no other `tell application`.
3. `.build/debug/macspace export two-displays --output /tmp/two.zsh` prints `Wrote /tmp/two.zsh`. Then `ls -l /tmp/two.zsh` shows `-rwxr-xr-x`, and `zsh -n /tmp/two.zsh` prints nothing.
4. `.build/debug/macspace export two-displays --format applescript --output /tmp/two.applescript && osacompile -o /tmp/two.scpt /tmp/two.applescript` finishes without errors.
5. `.build/debug/macspace export hostile-strings` shows a layout full of quotes, `$`, backticks and a `$(rm -rf /)` in a window title. Expect the title only inside `#` or `--` comment lines, and `'/Applications/It'\''s "odd" $dir/App.app'` in the launch line.
6. `.build/debug/macspace export two-displays --format bash; echo $?` prints an error and `1`. `.build/debug/macspace export nope; echo $?` prints an error and `3`.

Do not run the exported scripts on your real windows yet. That check belongs to T15 (the end-to-end checklist). Fixture layouts name apps such as Safari and Finder at fixed positions, so running them would move your real windows.

## Files worth reading, in order

1. `Sources/MacSpaceCore/Export/ScriptQuoting.swift`: the three quoting functions. Everything from a layout passes through them.
2. `Sources/MacSpaceCore/Export/ScriptExporter.swift`: builds both scripts (header, launch lines, shared AppleScript body).
3. `Sources/MacSpaceCLI/Commands/ExportCommand.swift`: the command (format check, load, write file, mode 0755).
4. `scripts/check-export.sh` and the new last step in `.github/workflows/ci.yml`: the CI check.
5. `Tests/MacSpaceCoreTests/ScriptExporterTests.swift`: the compile checks, quoting tests and the two golden scripts (the golden text shows exactly what a script looks like).
6. `Tests/MacSpaceCLITests/ExportCommandTests.swift`: exit codes and output.
7. `README.md`: the new Export section.

## Known limits and not tested

- The scripts have never been run against real windows (T15). CI only proves they are syntactically valid.
- Limitations are written at the top of every script: no display remapping, windows matched by order per app (not title), Accessibility and Automation permission needed for the app that runs the script, uninstalled apps skipped, apps without a bundle identifier launched but not placed, no Spaces, minimized/full-screen/hidden state and stacking order are best effort.
- An app that fails to launch is reported (stderr in zsh, `log` in AppleScript), but the script still waits for it until the shared 20-second deadline.
- Window titles are only written into comments, never used to match windows.
- Test count at the final head: 233 (21 exporter tests, 14 CLI export tests). The osacompile tests only run on macOS.
- One existing test line was edited outside the T12 file list: the "stub commands" test in `CLIFrameworkTests.swift` no longer lists `export`.
