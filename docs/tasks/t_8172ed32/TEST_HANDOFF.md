# T10 test handoff: CLI framework, list, show, delete, doctor

Card t_8172ed32. Branch `feat/t10-cli-framework` (local worktree branch `wt/t_8172ed32`), based on main cf12b4e.
CI (`macos-15`, job `ci`) on the exact head SHA is authoritative. The sandbox has no Swift unless you install a Linux toolchain yourself.

## Setup (only if you have a toolchain; otherwise read CI logs)

```sh
git fetch origin && git checkout feat/t10-cli-framework
swift format lint --strict --recursive Package.swift Sources Tests   # expect no output
swift build --build-tests
swift test                                                           # expect: Executed 139 tests, with 0 failures
```

On Linux running as root, `testDeleteRemovalFailureIsAnIOErrorExitOneNotThree` is skipped (root can delete from a read-only directory), so Linux-as-root reports "139 tests, with 1 test skipped". On the macOS runner it must run: 139 tests, 0 skipped.

New tests: 41 (CLIFrameworkTests 13, ListShowCommandTests 11, DeleteDoctorCommandTests 9, LayoutFormatterTests 8). The old `RunnerSmokeTests` (3) were replaced by the first group.

## Test cases per acceptance criterion (PLAN section 11, T10)

Test classes: `Tests/MacSpaceCLITests/*`, `Tests/MacSpaceCoreTests/LayoutFormatterTests.swift`. All CLI tests run `CLIRunner.run` with `FakeSystem` and a temp-directory store.

| AC | Test (class.method) | Expected |
|---|---|---|
| 1 | CLIFrameworkTests.testRootHelpExitsZeroAndListsAllSevenSubcommands | exit 0, stdout has `USAGE: macspace` and all 7 names, stderr empty |
| 1 | CLIFrameworkTests.testHelpOfEachSubcommandExitsZeroAndPrintsToStdout | `<cmd> --help` for save, restore, list, show, delete, export, doctor: exit 0, stdout `USAGE: macspace <cmd>`, stderr empty |
| 1 | CLIFrameworkTests.testVersionExitsZeroAndPrintsVersionToStdout | exit 0, stdout exactly `0.1.0\n` |
| 2 | testUnknownSubcommandExitsOneWithMessageOnStderr, testUnknownOptionExitsOneNotSixtyFour, testMissingArgumentExitsOne | exit 1, stdout empty, stderr non-empty (not 64) |
| 2 | testInvalidNameExitsOneForShowAndDelete | `show a/b`, `delete a/b`: exit 1, stderr names `a/b` |
| 3 | ListShowCommandTests.testShowMissingExitsThreeWithMessageOnStderr | exit 3, stderr `layout 'missing' not found` |
| 3 | testShowNewerSchemaExitsThreeWithLayoutPrefixAndUpgradeMessage | exit 3, stderr starts `layout 'newer': `, contains `schema version 2` and `Upgrade macspace`, stdout empty |
| 3 | testShowMissingSchemaVersionHasLayoutPrefix | exit 3, stderr `layout 'noversion': layout has no integer schemaVersion` |
| 3 | testShowMalformedJSONExitsThree, testShowSemanticallyInvalidLayoutExitsThree | exit 3, stdout empty |
| 3 | testShowValidLayoutMatchesGoldenText | exit 0, stdout equals the golden text in the test (read it), stderr empty |
| 4 | testListOnMissingDirectoryPrintsNoLayoutsSaved, testListOnEmptyDirectoryPrintsNoLayoutsSaved | exit 0, stdout `No layouts saved.\n` |
| 4 | testListOfValidLayoutsMatchesGoldenText | exit 0, golden table (home 0 apps 0 windows, work 2 apps 2 windows) |
| 4 | testListOfMixedValidityMatchesGoldenTextAndExitsZero | exit 0, `(invalid: ...)` rows for `{}` and a schema-2 file, valid row for `work` |
| 4 | testListShowsNotJsonFileAsInvalid | exit 0, `junk  (invalid: layout is not valid JSON` |
| 5 | DeleteDoctorCommandTests.testDeleteExistingExitsZeroAndRemovesTheFile | exit 0, stdout `Deleted layout 'work'.`, file gone |
| 5 | testDeleteMissingExitsThree, testDeleteTwiceSecondTimeExitsThree | exit 3 |
| 5 | testDeleteLeavesOtherLayoutsAlone | other file still exists |
| 6 | testDoctorWithAccessibilityDeniedExitsTwoWithInstructionsOnStdout | exit 2, instructions on stdout, stderr empty |
| 6 | testDoctorWithAccessibilityGrantedExitsZeroAndMatchesGoldenText | exit 0, golden 3-line text |
| 6 | testDoctorPrintsTheAutomationStateForEachPermissionState | granted, denied, not determined, unknown each printed |
| 7 | every CLI test above asserts both `out` and `err` | normal output on stdout only, errors on stderr only |

Architect-note items:

| Item | Test | Expected |
|---|---|---|
| ExitCode(2/3/4) and typed failures keep their codes | CLIFrameworkTests.testExitCodeErrorsKeepTheirCode, testFailureKeepsItsStatusAndPrintsToStderr | 0,1,2,3,4 returned unchanged, nothing printed for ExitCode |
| exit 2 end to end | testDoctorWithAccessibilityDeniedExitsTwo... | 2 |
| exit 3 end to end | show/delete missing | 3 |
| exit 4 | only through `CLIRunner.report` (no command returns 4 yet; `restore` is T11) | 4 |
| `LayoutStoreError.alreadyExists` / `writeFailed` → 1 | testStoreAndNameErrorsExitOne | 1, message on stderr (alreadyExists mentions `--force`) |
| `delete` removal failure → 1 not 3 | DeleteDoctorCommandTests.testDeleteRemovalFailureIsAnIOErrorExitOneNotThree | exit 1, file still present (skipped when running as root) |
| `LayoutError` unchanged, prefix added by the CLI only | testLayoutErrorsExitThree prints the bare `error.message` through `report`; the `layout '<name>': ` prefix is added in `CommandSupport.load` | |

LayoutFormatterTests cover date time-zone handling, number format, quoting/escaping of hostile titles, short ids, missing bundle id, unknown display, full-screen flag.

## Edge cases to check by hand (optional)

Build the binary, then:

```sh
export MACSPACE_LAYOUTS_DIR=$(mktemp -d)
.build/debug/macspace list; echo $?          # No layouts saved. / 0
.build/debug/macspace show nope; echo $?     # stderr: layout 'nope' not found / 3
.build/debug/macspace show a/b; echo $?      # stderr: layout name 'a/b' may only contain ... / 1
.build/debug/macspace doctor; echo $?        # Accessibility: NOT granted ... / 2 (main.swift uses SystemServices.unavailable until T13)
.build/debug/macspace save x; echo $?        # stderr: save: not implemented yet / 1
```

## Scope checks

- `git diff --name-only main` must list only: README.md, Sources/MacSpaceCLI/**, Sources/macspace/main.swift, Sources/MacSpaceCore/Present/LayoutFormatter.swift, Tests/MacSpaceCLITests/*, Tests/MacSpaceCoreTests/LayoutFormatterTests.swift, docs/tasks/t_8172ed32/*. `Package.swift` is not changed (both test targets already depend on MacSpaceTestSupport).
- `LayoutError.swift`/`LayoutCodec.swift` are untouched.
- CI grep check: no AppKit-family import in Core/CLI/TestSupport.
