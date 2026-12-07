# T11 owner guide: save and restore commands

## What changed and why
`macspace save <name>` and `macspace restore <name>` now do real work (they were "not implemented" stubs). `save`
reads displays, apps and windows and writes a layout file. `restore` loads it, makes a plan, and either prints the
plan (`--dry-run`, changes nothing) or carries it out and prints a summary. Exit codes follow the plan: 0 ok, 1 usage or
I/O, 2 Accessibility missing, 3 bad layout, 4 restore incomplete. `--timeout` (default now 20 s) must be a number above 0.

## Running it on the Mac
Not yet useful on the real system: `save` and `restore` still use `SystemServices.unavailable`, a placeholder that
says Accessibility is not granted. On your Mac today they print the Accessibility message and exit 2. The live
system layer arrives with T13 (capture side) and T14 (restore side). The behaviour is tested with fakes.

```sh
swift build
.build/debug/macspace save work        # prints the Accessibility message, exit 2 (placeholder system)
.build/debug/macspace restore work --timeout 0   # prints "--timeout must be a number greater than 0", exit 1
echo $?
swift test                              # 257 tests, 0 failures
```

## Manual checks
1. `macspace save a/b` -> error about the name, exit 1.
2. `macspace restore nope` -> exit 2 today (the permission check comes before the layout lookup).
3. With a layout file from the fixtures: `MACSPACE_LAYOUTS_DIR=Tests/MacSpaceCoreTests/Fixtures/layouts/valid .build/debug/macspace show single-display` still works (exit 0).
4. `macspace restore --help` lists `--dry-run` and `--timeout`.
5. Real save/restore round trips arrive with T13/T14.

## Files worth reading, in order
1. `Sources/MacSpaceCLI/Commands/SaveCommand.swift`: the save flow and the shared permission helper.
2. `Sources/MacSpaceCLI/Commands/RestoreCommand.swift`: timeout check, dry-run plan, executor call, exit 4.
3. `Tests/MacSpaceCLITests/SaveCommandTests.swift`: the fake machine and the save tests.
4. `Tests/MacSpaceCLITests/RestoreCommandTests.swift`: exit codes 0 to 4, dry run equals plan, real restore follows the plan.
5. `README.md`: the save and restore notes.

## Known limits
- No live system layer yet (above). Nothing was run against real windows.
- Dry run reads the machine itself (read-only calls) the same way the executor does, instead of reusing a private executor function; the test compares it to an independently built plan.
- `save` checks that the snapshot would pass validation but cannot fix a bad one; it reports exit 1.
- `CLIFrameworkTests`' stub test now covers `export` only.
