# T9 round 1 TEST_REPORT (tester)

Head under test: c6a49aa (code head 56afc00; c6a49aa differs only in docs/tasks/).

## Method
No Swift in sandbox; macos-15 `ci` is authoritative. Commands: `git diff 92e6288 HEAD -- Sources Tests`, `git diff --stat 92e6288 HEAD`, `gh run view 47937385504 --log | grep ...`, `gh pr checks 13`.
No tester-added tests: the developer's (a)-(d) already cover each required item with exact assertions, so no `*TesterTests.swift` was added.

## Required changes (verified by diff reading)
1. makePlan read errors: `readIssues` reset per `makePlan`, issue `could not read windows: <describe>` added only when the app has saved windows (`savedWindowCount > 0`), deduped, `notePermission` kept, merged as `readIssues + failures` in the report. Only the executed (last) plan counts. PASS.
2. Full-screen verification: `reached()` records `lastReadError`, keeps polling to the 2 s deadline, on timeout names the error (`enter full screen not confirmed: could not read windows: ...`), goes through `failure(...)` so permissionDenied lands in `permissionProblems` (deduped by notePermission). Non-throwing timeout keeps the old message. PASS.
3. Declined items (launch-wait poll errors, issue for apps without saved windows) not implemented: launch-wait path unchanged, savedWindowCount guard present. PASS.

## Test cases (CI run 47937385504 on 56afc00, macos-15, success)
| Case | Test | Result |
|---|---|---|
| (a) | testReadErrorOnRunningAppIsAFailureNamingTheError (failure names read error, exit 4) | pass |
| (b) | testPermissionDeniedReadIsAlsoAPermissionProblem | pass |
| (c) | testReadErrorBeforeLaunchThatClearsAfterReplanLeavesNoIssue | pass |
| (d) | testFullScreenVerificationReadErrorIsNamedAndListedAsPermissionProblem (2.0 s, 8 sleeps, exit 4) | pass |

Full suite: `Executed 225 tests, with 0 failures`; RestoreExecutorTests 27 tests, 0 failures.

## Acceptance criteria
All round-1 criteria (1-3 above and tests (a)-(d)) are covered. None uncovered.

## Notes on the handoff
- Handoff accurate. Docs-only run 47937628317 on c6a49aa was queued at start; see final CI result in the card summary.
- PR #13 body is intact (not truncated). Minor stale text: the "How to run it" section still says "198 before, plus 23 new" while the CI-evidence line says 27 new (225 total is correct). Cosmetic, not blocking.
