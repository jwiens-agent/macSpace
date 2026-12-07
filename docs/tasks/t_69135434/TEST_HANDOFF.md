# T8 Test handoff: Restore planner and plan rendering

Branch: `feat/t8-restore-planner` (from main ecf9adb, contains T1-T7 and T10). Files: `Sources/MacSpaceCore/Restore/RestorePlan.swift`,
`RestorePlanner.swift`, `Tests/MacSpaceCoreTests/RestorePlannerTests.swift`. No other source file changed.

## Setup
Swift is not available on the team sandbox: judge from the exact-head `ci` log (macos-15). To run locally on a Mac:
```
git fetch origin && git checkout feat/t8-restore-planner
swift build --build-tests
swift test --skip-build --filter RestorePlannerTests
swift test --skip-build
swift format lint --strict --recursive Package.swift Sources Tests
```
## Expected counts
`RestorePlannerTests`: 17 tests, 0 failures. Whole suite on a Linux toolchain (developer check): 198 executed, 1 skipped
(a platform skip that is not part of T8), 0 failures. On macOS CI expect the same 198 executed (read the exact number from the log;
the new tests add 17 to the previous total).

## Test cases (all in `RestorePlannerTests`)
| AC | Test | Input -> expected |
|---|---|---|
| 1 | `testStatusRunningByBundleId` | running app with same bundle id -> `.running(pid: 7)`, window matched by title |
| 1 | `testStatusRunningByPathWhenBundleIdAbsent` | saved app has only a path; running app has that path -> `.running(pid: 8)` |
| 1 | `testStatusRunningByPathWhenBundleIdDoesNotMatch` | bundle id differs, path equal -> running |
| 1 | `testStatusLaunchWhenOnlyInstalled` | not running, `locate` finds it -> `.launch`, windows `.pendingLaunch`, actions = `[launch]` |
| 1 | `testStatusNotFoundWhenNeitherRunningNorInstalled` | -> `.notFound`, windows `.unmatched`, no actions |
| 1 | `testFirstRunningInstanceWinsAndNonRegularAppsAreIgnored` | non-regular app with same id ignored; lowest-listed regular instance (pid 2) wins |
| 2 | `testTargetFramesEqualDisplayMapperOutput` | saved side display gone -> target frame == `DisplayMapper.mapFrame` (and differs from saved frame); reason `.mainFallback` |
| 2 | `testTargetFramesIdenticalWhetherRunningOrPendingLaunch` | same layout planned running and pending launch -> identical target frames and display names; `place` actions carry the same frames |
| 2 | `testUnchangedDisplayKeepsFrameWithoutClamp` | partly off-screen frame, unchanged display -> returned as saved (PLAN Q5) |
| 3 | `testFullActionListFollowsPlanOrder` | hidden app (saved hidden), hidden-now app with windows, saved-minimized window, saved-full-screen window, live full-screen window, live minimized window, two displays, pending launch, apps not in layout: asserts the complete 17-action list |
| 3 | `testMinimizedLiveWindowSavedMinimizedIsUnminimizedPlacedThenMinimized` | `[unminimize, place, minimize]` |
| 3 | `testUnmatchedWindowsAndExtraLiveWindowsGetNoActions` | unmatched saved window and extra live window get no actions |
| 3 | `testUnhideInStepTwoIsNotRepeatedInStepSeven` | exactly one `unhide` |
| 4 | `testRunningAppsNotInLayoutProduceNoActions` | extra running apps (one hidden) do not change the actions; empty layout -> no apps, no actions |
| 5 | `testRenderIsDeterministic` | two plans of the same input render identically |
| 5 | `testRenderGolden` | one plan with same display, name fallback, main fallback, running, launch, not found, unmatched window, saved hidden; exact text including the numbered action list |
| 5 | `testRenderEmptyPlan` | exact text for an empty layout |

## Manual checks for the tester
1. AC3: read `testFullActionListFollowsPlanOrder` and confirm the list against PLAN 4.4 steps 1-7 (launch; unhide; per window back to
   front exitFullScreen/unminimize/place; minimize; enterFullScreen; raise; hide then unhide). Back to front = highest saved `order` first.
2. AC5: read the golden string in `testRenderGolden`; confirm the display mapping reasons, statuses and action numbering.
3. Confirm `git diff --name-only origin/main...HEAD` lists only the three source/test files above and `docs/tasks/t_69135434/`.

## Interpretation notes (decisions made where PLAN 4.4 is silent)
- Window actions exist only for windows with a live match. Windows of a pending-launch app get no actions: the executor (T9) re-plans after the launch.
- `hide` for a saved-hidden app that is only being launched carries `pid: nil` (`AppTarget`).
- Step 2 `unhide` applies to any running hidden app with matched windows; step 7 re-hides it if it was saved hidden.
- Only `isRegular` running apps are considered when matching.
- Back-to-front ties (equal saved `order` across apps) keep layout order.
- DisplayMapper policy unchanged: equal visible frames -> frame unchanged even if the display id differs.
