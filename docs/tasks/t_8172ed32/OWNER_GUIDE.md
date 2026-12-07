# T10 owner guide: CLI framework, list, show, delete, doctor

Card t_8172ed32. Kanban card: t_8172ed32

## What changed and why

`macspace` now has its command-line shell. All seven commands are registered. Four work: `list`, `show`, `delete` and `doctor`. `save`, `restore` and `export` are placeholders that print "not implemented yet" to stderr and exit 1; tasks T11 and T12 replace them. The exit codes follow the plan: 0 success, 1 usage or I/O error, 2 Accessibility missing, 3 layout problem, 4 partial restore (nothing returns 4 yet). The live macOS layer (T13) is not wired in, so for now `doctor` always says Accessibility is not granted.

## Run it on the Mac

```sh
swift build
export MACSPACE_LAYOUTS_DIR=$(mktemp -d)    # a scratch layouts directory
.build/debug/macspace --help
.build/debug/macspace list
```

## Manual checks

1. `macspace list` with an empty directory → `No layouts saved.`, exit 0 (`echo $?`).
2. `macspace show nope` → `layout 'nope' not found` on stderr, exit 3.
3. `macspace show a/b` → name error on stderr, exit 1.
4. `macspace doctor` → "Accessibility: NOT granted" with the System Settings path, "Screen Recording: not required", an Automation line; exit 2.
5. `macspace save x` → `save: not implemented yet`, exit 1.
6. To see `list` and `show` with data, copy a fixture: `cp Tests/MacSpaceCoreTests/Fixtures/layouts/valid/two-displays.json $MACSPACE_LAYOUTS_DIR/demo.json`, then `macspace list` (one row with the capture time) and `macspace show demo` (displays, apps, windows). `cp Tests/MacSpaceCoreTests/Fixtures/layouts/invalid/newer-schema.json $MACSPACE_LAYOUTS_DIR/newer.json`: `list` shows `(invalid: ...)`, `show newer` prints `layout 'newer': ... Upgrade macspace.` and exits 3.
7. `macspace delete demo` → `Deleted layout 'demo'.`, exit 0; again → exit 3.

## Files worth reading, in order

1. `Sources/MacSpaceCLI/CLIEnvironment.swift` - the environment commands receive (fakes in tests, live in `main.swift`), `ExitStatus`, `CLIFailure`, `BufferOutput`.
2. `Sources/MacSpaceCLI/CLIRunner.swift` - the one place that turns errors into exit codes and decides stdout vs stderr.
3. `Sources/MacSpaceCLI/CommandSupport.swift` - name validation and layout loading (adds the `layout '<name>': ` prefix to schema-version errors).
4. `Sources/MacSpaceCLI/Commands/` - one file per command; `Save`, `Restore`, `Export` are stubs.
5. `Sources/MacSpaceCore/Present/LayoutFormatter.swift` - the text of `list` and `show`.
6. `Sources/macspace/main.swift` - wiring.
7. `Tests/MacSpaceCLITests/` and `Tests/MacSpaceCoreTests/LayoutFormatterTests.swift` - the golden outputs are the easiest way to see the exact text.

## Decisions made

- A layout store write or "already exists" error exits 1 and a failed delete (permissions) exits 1, per Q3. A missing or damaged layout exits 3.
- The date in `list`/`show` is in the local time zone; tests pin UTC.
- `show` quotes window titles and escapes control characters, so a hostile title cannot break the output.
- `CLIEnvironment` has one field beyond the plan's list, `timeZone` (default: local), so the golden text is deterministic.

## Known limits, not tested

- Exit code 4 is only tested through the runner's error mapping; no command returns it until T11.
- `doctor` cannot report real permissions until T13.
- The delete I/O-failure test needs a non-root user; it is skipped when run as root (on the macOS CI runner it runs).
- Nothing here was run on macOS by the developer; CI is the check. The local checks ran on Linux (Swift 6.0.3).

## Test count

139 tests in total at this head (41 new). See the PR for the CI run.
