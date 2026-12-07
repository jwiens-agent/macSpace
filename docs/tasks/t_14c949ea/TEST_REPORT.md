# T9 test report (tester)

No Swift in the sandbox; verified from the exact-head CI log. No tester tests added (23 developer tests cover all ACs).

Head e59c6b8 (headRefOid equals local HEAD before this report). `ci` run 47935369044 on that sha: success; log shows
`Executed 221 tests, with 0 failures`, RestoreExecutorTests suite passed, 23 cases passed. No warnings in Sources/Tests.

| AC | Tests | Result |
|----|-------|--------|
| 1 (SPEC AC6 1:1 log to plan) | testOperationLogMapsOneToOneOntoPlanActions | pass |
| 2 | testLaunchWaitsForWindowsThenPlacesThemAtTheTargets, testLaunchedAppWithNoSavedWindowsIsNotWaitedFor | pass |
| 3 | testWindowsThatNeverAppear..., testDeadlineIsOneOverallDeadline..., testPartlyAppeared... | pass |
| 4 | testIgnoredPositionIsRetriedExactlyOnce..., testSizeClampedByTheAppIsAWarning... | pass |
| 5 | testFailureOnOneWindowDoesNotStopTheOthers, testPermissionDenied... | pass |
| 6 | testAppNotFoundAndLaunchFailure..., testFailedLaunchDoesNotStopOtherLaunches | pass |
| 7 | transitions, hidden-launched-app-via-pid (decoy), hide-never-shows-up, full-screen polling x2 | pass |
| 8 | testReportGolden etc. | pass; golden text checked by hand against TEST_HANDOFF.md and PLAN |

Scope: diff vs main touches only the three T9 files plus docs/tasks. No Thread.sleep/Date() in the code or tests.
Handoff issues: none (it says docs run may be pending; it was green).
