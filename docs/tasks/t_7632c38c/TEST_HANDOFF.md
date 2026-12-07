# T11 test handoff: save and restore commands

Branch `feat/t11-save-restore`. Card t_7632c38c. The sandbox has no Swift/Xcode, so the authoritative run is the
`ci` job (macos-15) on the exact head sha of the PR. A Linux Swift 6.0.3 run by the developer gave the same counts.

## Setup (on a Mac, or read the CI log)

```sh
git fetch origin && git checkout feat/t11-save-restore
swift build
swift test            # full suite
swift format lint --strict -r Sources Tests
```

## Expected counts at the final head

- Full suite: **257 tests executed, 0 failures** on macos-15 CI (225 before T11, +32 new). On Linux the same suite shows 257 executed with 1 macOS-only test skipped.
- `SaveCommandTests`: **11**, `RestoreCommandTests`: **21**.
- `CLIFrameworkTests.testStubCommandsExitOneAndSayNotImplementedOnStderr` still runs, but now only for `export`
  (the one allowed change to that file: `save` and `restore` are no longer stubs).

## Test cases (all via `CLIRunner.run` with fakes and a temp-dir store)

Scene: two displays; Safari with windows Apple (main) and Say (side display); Notes hidden with window Todo.

### AC1 `save`
| Test | Input | Expected |
|---|---|---|
| testSaveWritesTheFileAndPrintsTheSummary | `save work` | exit 0; stdout `Saved layout 'work': 2 apps, 3 windows, 2 displays → <dir>/work.json`; file exists |
| testSavedFileDecodesAndMatchesTheFakeState | load `work` | displays, apps, hidden flags, every window frame, display id and relativeFrame equal the fake state |
| testExistingNameWithoutForceExitsOne... | `save work` twice | exit 1, stderr has "already exists" and `--force`, file bytes unchanged |
| testForceOverwritesAnExistingLayout | `save work --force` | exit 0, layout replaced |
| testInvalidNamesExitOne | `a/b`, `.hidden`, empty, `x y`, `café` | exit 1, nothing written |
| testMissingAccessibilityExitsTwo... | Accessibility denied | exit 2, instructions on stderr, nothing written |

### Save failure paths
| Test | Expected |
|---|---|
| testAnInvalidSnapshotIsAnErrorAndNothingIsWritten | no displays reported: exit 1, stderr `cannot save`, no file |
| testAnInvalidSnapshotDoesNotTouchAnExistingLayoutOnForce | same with `--force`: existing file unchanged |
| testAnUnwritableStoreExitsOne | a regular file where the layouts dir should be: exit 1 (`LayoutStoreError.writeFailed`) |
| testSaveAppsWithoutWindowsAreKept, testSaveHelpMentionsForce | app with no windows kept; help lists `--force` |

### AC2 `restore` exit codes
| Test | Expected |
|---|---|
| testRestoreExitsZeroAndPrintsTheReport | 0, `Windows placed: 3 of 3`, `Result: complete` |
| testMissingAccessibilityExitsTwoForRestoreAndDryRun | 2 for both forms, no writes |
| testMissingLayoutExitsThree / testInvalidLayoutExitsThree | 3 (missing; not JSON; also with `--dry-run`) |
| testNewerSchemaExitsThreeNamingTheLayoutAndTheUpgrade | 3, stderr starts `layout 'future': ` and contains `Upgrade macspace` |
| testAnAppThatIsNotFoundExitsFour | **exit 4**, `Apps not found (1):` |
| testAnUnmatchedWindowExitsFour | exit 4, `Windows not matched (1):` |
| testTimeoutDefaultsToTwentySecondsAndExitsFour | no `--timeout`: fake clock ends at 20 s, exit 4 |
| testTimeoutOptionSetsTheWait, testAFractionalTimeoutIsAccepted | `--timeout 3` -> 3 s; `--timeout=0.5` -> 0.5 s |
| testALaunchedAppWithEnoughTimeIsPlacedAndExitsZero | launch delay 4 sleeps, `--timeout 5`: exit 0, windows at saved frames |
| testBadTimeoutsExitOneAndDoNothing | `0`, `-1`, `abc`, empty, `nan`, `inf`, `-0.5`, `1e999`, `--timeout=-1`: exit 1, stderr names `--timeout`, no writes |
| testInvalidNameExitsOne | `restore a/b`: 1 |

Exit code 0, 1, 2, 3 and 4 are all covered at command level (4: not found, unmatched, timeout).

### AC3 AC6 at CLI level
- testDryRunOutputEqualsPlanRenderAndARealRestoreFollowsThatPlan: `--dry-run` stdout `==` `plan.render()` of an independently built plan; then a real `restore` leaves `windows.operations == expectedOperations(plan.actions)` (place = position, size, position) and `hiddenLog == hide/unhide actions`.
- testDryRunTargetFramesEqualTheFramesActuallySetWhenAnAppIsLaunched: Mail not running; dry-run text equals the plan and shows `200,150 900x650` and `1700,0 700x500`; the real restore sets exactly those frames.

### AC4 dry run is read-only
testDryRunMakesNoWindowWriteAndNoLaunch (operation log, hidden log, launch log and activate log empty; running apps and clock unchanged), testDryRunExitsZeroEvenWhenAppsAreNotFound, testDryRunIgnoresAnInvalidTimeoutOnlyByRejectingIt.

### AC5
testSaveThenRestoreAgainstTheSameStateExitsZeroAndPlacesEveryWindowAtItsSavedFrame: `save round`, move every window, `restore round`: exit 0 and all 3 windows at their saved frames. testRestoreDoesNotTouchAppsThatAreNotInTheLayout: no operation on a foreign window.

## Edge cases and failure paths to check by hand in the code
- Order of checks: name and `--timeout` (exit 1), then Accessibility (exit 2), then layout load (exit 3).
- `save` checks "exists" before capturing, and validates `decode(encode(layout))` before writing.
- `restore --timeout` default is 20 (the T10 stub used 10): `RestoreCommand.timeout`.
- Only `SaveCommand.swift`, `RestoreCommand.swift`, the two test files, `README.md` (Commands block and bullets for save/restore) and this folder changed, plus the one-line array in `CLIFrameworkTests.swift`.
- The helpers `CommandSupport.permissionFailure` / `requireAccessibility` live in `SaveCommand.swift` as an extension (CommandSupport.swift is outside this task's files).

## Full suite
`swift test` -> `Executed 257 tests, with 0 failures` (CI run 47943491858 on 093ee03).
