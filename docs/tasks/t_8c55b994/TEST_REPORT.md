# T6 Window matching: test report (tester)

Sandbox has no Swift; verification is from exact-head CI logs (run 47914508102, head d8e5055) plus reading code and tests against PLAN 4.3 and the T6 criteria. No tester tests were added: the 9 developer tests already cover every criterion.

## Cases (all from the CI log: `Executed 9 tests, with 0 failures`)
| Test | AC | Result |
|---|---|---|
| testTitleMatchWhenLiveOrderDiffers | 1, 8 | pass |
| testOrderFallbackForChangedTitles | 2, 8 | pass |
| testDuplicateTitlesPairedInOrder | 3 | pass |
| testEmptyTitlesMatchByOrderOnly | 4 | pass |
| testExtraLiveWindowsReturnedAndNeverPaired | 5 | pass |
| testMissingWindowsReportedUnmatched | 6 | pass |
| testNonStandardLiveWindowsIgnored | 7 | pass |
| testSavedSortedByOrderAndIndicesRefSavedArray | PLAN 4.3 sort | pass |
| testEmptyInputs | edge | pass |

## Commands
- `gh pr view 8 --json headRefOid,isDraft` -> d8e5055, draft
- `gh pr checks 8` -> ci pass (run 47914508102)
- `gh run view 47914508102 --log | grep ...` -> Lint, Core purity and Build (warnings-as-errors) passed; WindowMatcherTests 9/0 failures; full suite 101 tests, 0 failures.

## Full suite
101 tests, 0 failures (matches handoff).

## Uncovered criteria
None. The PR diff touches only WindowMatcher.swift, WindowMatcherTests.swift and docs/tasks/t_8c55b994/.

## Handoff notes
Handoff accurate and followable. Implementation read against PLAN 4.3: two passes, empty titles skipped in pass 1, non-standard filtered, stable sort by `order`, extraLive in AX order. The tests cover a narrow set of scenarios (no mixed duplicate-title-plus-fallback case), but nothing is wrong.
