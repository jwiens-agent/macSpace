# T9 round 1: test handoff (card t_bd7c40bd)

Branch `feat/t9-restore-executor`, PR #13. Code head: `56afc00` (previous head `92e6288`). Only `RestoreExecutor.swift` and `RestoreExecutorTests.swift` changed in code.
CI evidence: run 47937385504 on 56afc00, green. `Executed 225 tests, with 0 failures` (221 before + 4 new; `RestoreExecutorTests` is now 27 tests).

## What changed
1. `makePlan` no longer drops `windows(of:)` errors. For a layout app with saved windows it records `RestoreIssue(app, detail: "could not read windows: <error>")` in `failures`. `notePermission` is kept. The issues are replaced on every `makePlan`, so only the executed plan counts (no stale or duplicate issue). Apps with no saved windows get no issue. Launch-wait poll errors are still tolerated (architect declined).
2. Full-screen verification keeps polling to the 2 s deadline when a read throws. On timeout with a read error the detail is `enter full screen not confirmed: could not read windows: <error>`, and `permissionDenied` goes to `permissionProblems` once. With no read error the old text `... did not take effect within 2 seconds` is unchanged.

## Verify
Setup: `git fetch origin && git checkout feat/t9-restore-executor`. No Swift in the sandbox, so use the CI log:
`gh run view 47937385504 --log | grep -E "Executed 225 tests|RestoreExecutorTests test(ReadError|PermissionDeniedRead|FullScreenVerification)"`
Expected: four `passed` lines below and `Executed 225 tests, with 0 failures`. On a Mac: `swift test` (expect 225), `swift test --filter RestoreExecutorTests` (expect 27).

| Case | Test | Expected |
|---|---|---|
| (a) | testReadErrorOnRunningAppIsAFailureNamingTheError | failures == [Mail: "could not read windows: cannot complete"], no permission problems, exit 4 |
| (b) | testPermissionDeniedReadIsAlsoAPermissionProblem | same with "permission denied" and permissionProblems == ["list windows of Mail: permission denied (check Accessibility)"], exit 4 |
| (c) | testReadErrorBeforeLaunchThatClearsAfterReplanLeavesNoIssue | pre-launch read fails, post-launch re-plan succeeds: failures empty, unmatched empty, placed 2, exit 0 |
| (d) | testFullScreenVerificationReadErrorIsNamedAndListedAsPermissionProblem | clock at 2.0 s, 8 sleeps, failure "enter full screen not confirmed: could not read windows: permission denied", one permission entry, exit 4 |

Existing `testFullScreenThatNeverShowsUpFailsAfterTwoSeconds` must still pass (old text).
Diff to read: `git diff 92e6288 HEAD -- Sources` (small: `readIssues`, `savedWindowCount`, `lastReadError`, `failures: readIssues + failures`).

## Not done on purpose
Launch-wait poll errors, and issues for apps without saved windows (declined by architect). Optional items skipped.
