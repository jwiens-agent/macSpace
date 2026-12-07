# T4 owner guide: layout names and store

Kanban card: t_6a440747

## What changed and why
macSpace needs somewhere to keep saved layouts. T4 adds `LayoutName`, which checks that a name is safe to use as a file name (letters, digits, `.`, `_`, `-`, at most 100, no leading dot). It also adds `LayoutStore`, which saves, loads, lists and deletes `<name>.json` files in one directory. The default directory is `~/Library/Application Support/macSpace/layouts`. The environment variable `MACSPACE_LAYOUTS_DIR` overrides it, which tests and CI use. Saves are atomic, so a crash cannot leave a half-written file. Nothing user-visible exists yet: the CLI commands that use the store arrive in later tasks.

Behavior worth knowing:
- Saving over an existing name fails with `alreadyExists` unless `overwrite: true`; the old file is untouched.
- `save` encodes first, so an invalid layout throws `LayoutError.invalid` and writes nothing. `load` passes the codec's `LayoutError` through unchanged.
- `list` reads only `*.json` files, sorted by name. A broken file still appears, with its error, so one bad file never hides the others. A missing directory gives an empty list.

## How to run it on the Mac
```
git fetch origin && git checkout feat/t4-names-store
swift test --filter LayoutNameTests
swift test --filter LayoutStoreTests
swift test
```
Expected: 5 and 15 tests pass; the full suite runs 69 tests with 0 failures. The tests use temporary directories only.

## Manual checks
1. `swift test --filter LayoutStoreTests` shows 15 passing tests.
2. Open the PR's `ci` run: the lint step and the test step are green, with "Executed 69 tests, with 0 failures".
3. Confirm `~/Library/Application Support/macSpace` was not created by running the tests.

## Files to read, in order
1. `Sources/MacSpaceCore/Persistence/LayoutName.swift`: name rules and `LayoutNameError`.
2. `Sources/MacSpaceCore/Persistence/LayoutStore.swift`: the store, `LayoutStoreError`, `LayoutListing`, `LayoutSummary`.
3. `Tests/MacSpaceCoreTests/LayoutNameTests.swift`: valid and invalid names.
4. `Tests/MacSpaceCoreTests/LayoutStoreTests.swift`: one test per acceptance criterion.

## Interface choices (PLAN left these open)
- `LayoutStoreError.alreadyExists` carries a `LayoutName`. `LayoutListing` is `name: String` plus `result: Result<LayoutSummary, LayoutError>`; its name is a `String` because a stray file such as `a b.json` is not a valid `LayoutName` but still gets listed (it will show the codec's result for its content).
- `LayoutStore.save` also throws `LayoutStoreError.writeFailed` for disk errors, and `delete` throws `LayoutError.notFound`.

## Known limits
- The exists-then-write check for "no overwrite" is not race-free against another process saving the same name at the same moment.
- Not tested: permission-denied and full-disk failures, and file names that decode fine but are invalid as `LayoutName` (listed as-is).
- I could not run Swift locally (no toolchain in the sandbox); CI on macos-15 is the evidence.
