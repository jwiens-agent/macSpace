# T8 Test report (tester)

PR #11, developer head 45b07c3. No Swift in the tester sandbox, so the verdict rests on the exact-head `ci` log (run 47927665826, macos-15) plus a hand check. I added no new tests.

## Cases (all PASS in CI log)
`RestorePlannerTests`: 17 executed, 0 failures.
- AC1: testStatusRunningByBundleId, testStatusRunningByPathWhenBundleIdAbsent, testStatusRunningByPathWhenBundleIdDoesNotMatch, testStatusLaunchWhenOnlyInstalled, testStatusNotFoundWhenNeitherRunningNorInstalled, testFirstRunningInstanceWinsAndNonRegularAppsAreIgnored
- AC2: testTargetFramesEqualDisplayMapperOutput, testTargetFramesIdenticalWhetherRunningOrPendingLaunch, testUnchangedDisplayKeepsFrameWithoutClamp
- AC3: testFullActionListFollowsPlanOrder, testMinimizedLiveWindowSavedMinimizedIsUnminimizedPlacedThenMinimized, testUnmatchedWindowsAndExtraLiveWindowsGetNoActions, testUnhideInStepTwoIsNotRepeatedInStepSeven
- AC4: testRunningAppsNotInLayoutProduceNoActions
- AC5: testRenderIsDeterministic, testRenderGolden, testRenderEmptyPlan

Full suite: 198 executed, 0 failures (was 181; +17).

## Commands
- `gh pr view 11 --json headRefOid,statusCheckRollup` : head 45b07c3, `ci` SUCCESS
- `gh run view 47927665826 --log | grep ...` : per-test pass lines and totals above
- `git diff --name-only origin/main...HEAD` : only RestorePlan.swift, RestorePlanner.swift, RestorePlannerTests.swift, docs/tasks/t_69135434/*. T3/T5/T6 untouched.

## Manual checks
- AC3 list (17 actions) checked against PLAN 4.4 steps 1-7: launch; unhide Mail; per window back-to-front (highest saved order first) exitFullScreen/unminimize/place; minimize; enterFullScreen; raise back-to-front excluding minimized and full-screen windows; hide, then unhide of Calendar. Correct. It includes a hidden app, minimized window, full-screen window, a live full-screen window leaving full screen, and two displays.
- AC5 golden text: mapping reasons, statuses (running, launch, not found, saved hidden), unmatched window, and numbered actions (zsh, Docs, Apple placement order; minimize; raise order; hide) are consistent with PLAN 4.4.

## Uncovered criteria
None.

## Handoff notes
Handoff was clear. Interpretation notes (no window actions for pending-launch apps, hide with pid nil, tie order) are reasonable where PLAN 4.4 is silent; T9 should be aware of them.
