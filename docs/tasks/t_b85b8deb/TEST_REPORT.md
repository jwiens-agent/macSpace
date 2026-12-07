# T3 test report (tester)

PR #6, code head `d703dbc`, CI run 47909594012 (ci success). No Swift in the tester sandbox, so verdicts come from exact-head CI logs plus reading the code. I added no tests: the 23 developer tests cover every criterion.

## Commands
- `gh run view 47909594012 --log | grep -E "FakesTests.*passed|Executed [0-9]+ tests"`
- `git diff --name-only origin/main...HEAD` (scope check)
- Read `Sources/MacSpaceCore/System/SystemProtocols.swift` against PLAN section 3; read `Package.swift`.

## Results
| AC | Evidence | Result |
|---|---|---|
| AC1 API matches section 3 | Every type, protocol, method signature, enum case and `SystemServices.unavailable` match section 3. Only additions are public memberwise inits and `WindowRef(raw:)`, listed in the PR body. | pass |
| AC2 unavailable | `testUnavailableReportsNothingAndNoPermission`, `testUnavailableThrowsNotImplementedForEveryOtherCall`, `testUnavailableClockMovesForward` passed in CI | pass |
| AC3 launch after K sleeps | `testLaunchedAppWindowsAppearOnlyAfterKSleeps`, `testZeroDelayShowsWindowsImmediately`, `testFakeConvenienceInitializerWiresClockToWindowSystem`, `testFakeServicesShareOneSetOfFakes` passed | pass |
| AC3 operation log order | `testOperationLogRecordsCallsInOrderAndAppliesThem` passed | pass |
| AC3 failure per ref | `testInjectedFailureThrowsOnlyForThatRef`, `testInjectedFailureCanBeLimitedToNCalls` passed | pass |
| AC3 clamp via frame(of:) | `testMinimumSizeClampIsVisibleThroughFrame`, `testIgnoredPositionLeavesFrameUnchanged` passed | pass |
| AC4 TestSupport isolation | `Package.swift`: `MacSpaceTestSupport` is a dependency only of `MacSpaceCoreTests` and `MacSpaceCLITests`; not of `MacSpaceCLI`, `MacSpaceSystem` or `macspace` | pass |
| Extra tests | The other 10 FakesTests passed (all 23 named in the log) | pass |

## Full suite
CI log: `FakesTests` executed 23 tests, 0 failures; full suite `Executed 72 tests, with 0 failures`. Matches the handoff and PR body count (49 + 23).

## Scope
Diff vs main: SystemProtocols.swift, Fakes.swift, LayoutBuilder.swift, FakesTests.swift, deleted Placeholder.swift, docs/tasks/t_b85b8deb/. Nothing of T4 or T5.

## Uncovered criteria
None.

## Handoff notes
- The handoff said the docs-only head `d457d67` has no CI run; GitHub did create run 47910068623 on it. Its result is recorded in the verdict.
