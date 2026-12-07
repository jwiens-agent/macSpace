# T9 Restore executor and report: owner guide

## What changed and why

`macspace restore` needs an engine that actually moves the windows. T9 adds it, as pure logic in `MacSpaceCore` that talks to the system only through the interfaces from T3. It carries out the plan that T8 makes, step by step: launch missing apps, wait (up to the timeout) for their windows, read the state again and re-plan, then place windows, change minimized and full-screen state, raise, hide and unhide. A single failure never stops the rest. It then produces a report: how many windows were placed, which were not matched or not placed, which apps were not found, permission problems and warnings, and an exit code (0, or 4 when something is missing).

Nothing in the CLI calls it yet (T11 wires up `restore`), and the live macOS layer is T14, so there is nothing to run on a Mac for this task. It is tested with the fake system on GitHub Actions.

Decision from the architect that is implemented: a hidden app that still has to be launched shows `hide <app>` in the preview plan, but that entry has no pid. The real hide is done from the plan made after the launch, with the launched app's pid. An app is never found by its display name.

## How to run it

The task has no user-visible command. To see the proof:

1. Open the pull request (PR #13, draft) and its checks, or run `gh run view 47934584267` .
2. The `ci` job must be green. In the `Test` step log, look for `Executed 221 tests, with 0 failures` (198 before, plus 23 new in `RestoreExecutorTests`).
3. On a Mac with Xcode you can run `swift test --filter RestoreExecutorTests`; expect 23 tests passing.

## Manual checks

| Check | Expected |
|-------|----------|
| In the CI log, find `testOperationLogMapsOneToOneOntoPlanActions` | passed. This is the "restore does what `--dry-run` shows" test (SPEC acceptance criterion 6): the recorded window operations match the plan actions one to one, in order |
| Find `testHiddenAppThatMustBeLaunchedEndsHiddenThroughItsLaunchedPid` | passed. The hide goes to the launched process, and a same-named other app is untouched |
| Find the timeout tests `testWindowsThatNeverAppearStopAtTheDeadlineAndAreUnmatched` and `testDeadlineIsOneOverallDeadlineAndLastSleepIsShortened` | passed. No real waiting happens in tests; a fake clock is used |
| Open `Tests/MacSpaceCoreTests/RestoreExecutorTests.swift`, `testReportGolden` | The expected text is the summary the user will see. Read it for wording |
| `git diff --stat origin/main...HEAD` | Only the 3 T9 files and `docs/tasks/t_14c949ea/` |

## Files worth reading in the diff, in order

1. `Sources/MacSpaceCore/Restore/RestoreReport.swift`: the report data, `exitCode` and `render()` (the summary text).
2. `Sources/MacSpaceCore/Restore/RestoreExecutor.swift`: `run(layout:timeout:)` (launch, wait, re-plan, execute), then `place` (position, size, position, read back, one retry), `setFullScreen` (polls up to 2 s) and `makeReport`.
3. `Tests/MacSpaceCoreTests/RestoreExecutorTests.swift`: one test group per acceptance criterion.
4. `docs/tasks/t_14c949ea/TEST_HANDOFF.md`: the test list for the tester.

## Behaviour in short

- Waiting: every 0.25 s, until each launched app shows at least as many standard windows as were saved, or until `--timeout` seconds have passed (one deadline for all apps).
- Place: set position, size, position, read the frame back. If the position is off by more than 2 points, try once more; still off means "not placed" (exit 4). A size the app changed itself is a warning only (exit 0).
- Full screen: after switching, wait up to 2 s for the window to show the new state; otherwise it counts as a failed operation.
- Apps that are not in the layout are never touched, and their windows are not even read.

## Known limits, not tested

- Real macOS behaviour (Accessibility calls, animations, apps that open windows slowly) is not covered; the live layer arrives in T13 and T14 and the owner checks it then.
- The CLI wiring, the `--dry-run` print and exit-code mapping are T11.
- Windows of an app that was not found are counted in the "of N" total but listed only under "Apps not found".
- `run` returns the plan made after launching when apps were launched, otherwise the first plan. If you want the very first plan always, say so.
- The tests ran on CI only: this sandbox has no Swift. A first CI run failed on a lint layout and a Carbon name clash in test code (`WindowRef`); both are fixed in the final head.
