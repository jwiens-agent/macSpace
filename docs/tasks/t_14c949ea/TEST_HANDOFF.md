# T9 Restore executor and report: test handoff

Card: t_14c949ea. Branch `feat/t9-restore-executor` (local worktree branch `wt/t_14c949ea`). PR #13 (draft).
CI evidence (round 1 fix): run 47937385504 on head 56afc00 (earlier: run 47934584267 on head e73bea5 (lint, purity, build with no warnings, test, install smoke all green; 225 tests, 0 failures, of which 27 are the new `RestoreExecutorTests`).

## Setup

The sandbox has no Swift. Judge from the CI log of the exact head:

```sh
gh pr view 13 --json headRefOid          # must equal your local HEAD
gh run list --branch feat/t9-restore-executor --limit 3
gh run view 47934584267 --log > /tmp/ci.log
grep -E "RestoreExecutorTests.*(passed|failed)" /tmp/ci.log
grep -E "Executed [0-9]+ tests" /tmp/ci.log | tail -1     # expect: Executed 225 tests, with 0 failures
```

Docs-only commits follow e73bea5; run 47935176889 on head c461192 (the docs commit) is also green. Check with `git diff --name-only e73bea5 HEAD`: only `docs/tasks/t_14c949ea/` files.

On a Mac with Xcode: `swift test --filter RestoreExecutorTests` (expect 27 tests, 0 failures) and `swift test` (expect 225).

## Files changed (only the T9 files plus docs)

- `Sources/MacSpaceCore/Restore/RestoreExecutor.swift` (new)
- `Sources/MacSpaceCore/Restore/RestoreReport.swift` (new)
- `Tests/MacSpaceCoreTests/RestoreExecutorTests.swift` (new)
- `docs/tasks/t_14c949ea/*`

`git diff --stat origin/main...HEAD` must show nothing else. RestorePlanner, RestorePlan, DisplayMapper, WindowMatcher, Fakes and LayoutBuilder are untouched.

## Test cases (all in `RestoreExecutorTests`)

| AC | Test | Input | Expected |
|----|------|-------|----------|
| 1 (SPEC AC6) | `testOperationLogMapsOneToOneOntoPlanActions` | 3 running apps (one with a minimized window, one saved full screen and live full screen, one hidden now), plus an unrelated app | `plan` equals the plan computed independently before the run. `FakeWindowSystem.operations` equals the plan actions mapped one to one (place is position, size, position). `hiddenLog` equals the plan's hide/unhide actions. The plan contains all 8 non-launch action kinds. Zero sleeps. Placed 4 of 4, exit 0 |
| 2 | `testLaunchWaitsForWindowsThenPlacesThemAtTheTargets` | App not running, windows appear after 3 sleeps | 1 launch, exactly 3 sleeps of 0.25 s, windows at the planned frames, ops equal the re-plan actions, exit 0 |
| 2 | `testLaunchedAppWithNoSavedWindowsIsNotWaitedFor` | Launched app with no saved windows | 0 sleeps |
| 3 | `testWindowsThatNeverAppearStopAtTheDeadlineAndAreUnmatched` | Windows never appear, timeout 1 | 4 sleeps, clock at 1.0, no window operations, both windows unmatched, exit 4 |
| 3 | `testDeadlineIsOneOverallDeadlineAndLastSleepIsShortened` | Two launched apps, timeout 0.625 | sleeps `[0.25, 0.25, 0.125]` (one deadline for both apps) |
| 3 | `testPartlyAppearedWindowsPlaceWhatIsThereAndReportTheRest` | 2 saved windows, 1 appears | 1 placed, the other unmatched, exit 4 |
| 4 | `testIgnoredPositionIsRetriedExactlyOnceThenReportedNotPlaced` | `ignoresPosition` window | 4 setPosition and 2 setSize calls (one retry), reported not placed with "position ignored (wanted 100,100 800x600, found 5,5 800x600)", exit 4 |
| 4 | `testSizeClampedByTheAppIsAWarningWithExitZero` | `minimumSizes` 900x700 | placed, warning text, exit 0, 1 setSize call (no retry) |
| 5 | `testFailureOnOneWindowDoesNotStopTheOthers` | Failure injected on one window | The other window is placed and raised; failed window listed under not placed ("injected") and failed operations ("raise failed: injected"); exit 4 |
| 5 | `testPermissionDeniedIsListedAsAPermissionProblem` | `.permissionDenied` injected | Two permission problem lines (place, raise) |
| 6 | `testAppNotFoundAndLaunchFailureAreReportedAndOthersGoOn` | One app not installed, one whose launch throws, one running, one unrelated | Apps not found: "Ghost: not installed", "Broken: launch failed: boom"; running app placed; no sleeps; unrelated app gets no operations and no hide/unhide; exit 4 |
| 6 | `testFailedLaunchDoesNotStopOtherLaunches` | One launch fails, another succeeds | Other app launched, waited for (2 sleeps), placed; the failed app is not launched again by the re-plan |
| 7 | `testUnhideMinimizeAndFullScreenTransitionsAreApplied` | Hidden-now app, windows needing minimize, enter and leave full screen, unminimize | Final window states are as saved; order: leave full screen and unminimize before place, minimize and enter full screen after; minimized and full-screen windows not raised |
| 7 | `testHiddenAppThatMustBeLaunchedEndsHiddenThroughItsLaunchedPid` | Hidden app that must be launched, plus a running decoy with the same name and another bundle id | First plan has `.hide(pid: nil)`; run ends with `hiddenLog == [pid 1000 hidden]`; the launched app is hidden; the decoy (pid 50) is not |
| 7 | `testHideOfAnAppThatNeverShowsUpIsSkippedNotResolvedByName` | Launch fails, decoy with the same name running | No setHidden call at all |
| 7 | `testFullScreenTransitionIsPolledUntilItShowsUp` | State shows after 3 polls (wrapper) | 3 sleeps, exit 0 |
| 7 | `testFullScreenThatNeverShowsUpFailsAfterTwoSeconds` | State never shows | 8 sleeps, clock at 2.0, failure "enter full screen did not take effect within 2 seconds", exit 4 |
| 8 | `testReportGolden` | Report with every section | Exact text, see below |
| 8 | `testCleanReportGoldenAndWarningsDoNotChangeTheExitCode`, `testEachKindOfProblemAloneGivesExitCodeFour`, `testRealRunReportRendersEndToEnd` | Clean, warnings only, each problem kind alone, a real run | Exit 0, 0, 4 for each, and the exact text |
| extra | `testWindowsOfAMissingDisplayAreMovedOntoTheConnectedOne`, `testExtraLiveWindowsAreNeverTouched` | Missing display; extra live window | Frame equals the planner target and is on screen; extra window has no operation |

### Golden report text (check by hand against `testReportGolden`)

```
Restore summary
  Windows placed: 3 of 8
  Windows not matched (2):
    Safari "Docs"
    Notes (untitled)
  Windows not placed (1):
    Terminal "build": position ignored (wanted 100,100 800x600, found 5,5 800x600)
  Failed operations (1):
    Mail "Inbox": minimize failed: the window is gone
  Apps not found (2):
    Ghost: not installed
    Broken: launch failed: boom
  Permission problems (1):
    place Terminal "build": permission denied (check Accessibility)
  Warnings (1):
    Safari "Apple": size is 700x500, wanted 800x600
Result: incomplete (exit code 4)
```

Sections with no entries are left out. The last line is `Result: complete` when the exit code is 0.

## Edge cases and failure paths to review in the code

- A pid-less `.hide` or `.unhide` is never executed and the app is never looked up by name (`Run.setHidden`).
- `launch` actions are executed once, before the wait. The re-plan's `launch` actions (an app whose launch failed is still "installed") are skipped, so a failed launch is not retried.
- Apps that are not named by the layout are not even read (`Run.isInLayout`): no `windows(of:)` call for them.
- Windows of an app that was not found (or failed to launch) count in "of N" but are listed only under "Apps not found", not also under "not matched".
- Waiting uses only `clock.sleep`; no `Thread.sleep` or `Date()`.
- Design choice to confirm: `run` returns the plan made after the launch when apps were launched (its apps carry the launched pids), else the first plan.

## Full suite

```sh
swift test      # on macOS: Executed 225 tests, with 0 failures
```
Before T9 the total was 198 (225 minus 27).
