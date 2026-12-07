# T6 Window matching: test handoff

Sandbox has no Swift; CI (`ci` job, macos-15) is authoritative.

## Setup (on a Mac)
    git fetch origin && git checkout feat/t6-window-matching
    swift build --build-tests

## Run
    swift test --filter WindowMatcherTests      # expect 9 tests, 0 failures
    swift test                                  # full suite; expect 101 tests, 0 failures (CI run 47913987068)
    swift format lint --strict --recursive Package.swift Sources Tests   # expect no output

## Test cases (all in Tests/MacSpaceCoreTests/WindowMatcherTests.swift)
| Test | Input | Expected | AC |
|---|---|---|---|
| testTitleMatchWhenLiveOrderDiffers | saved A,B,C; live C,A,B | pairs live refs [2,3,1], all `.title`, nothing unmatched/extra | 1, 8 |
| testOrderFallbackForChangedTitles | saved A,B,C; live x,B,y | refs [1,2,3]; kinds [.order,.title,.order] | 2, 8 |
| testDuplicateTitlesPairedInOrder | saved Doc,Doc; live Doc,Doc | refs [1,2], `.title` | 3 |
| testEmptyTitlesMatchByOrderOnly | saved "","" ; live "x","" | refs [1,2], both `.order` (live "" is not title-matched) | 4 |
| testExtraLiveWindowsReturnedAndNeverPaired | saved A; live Z,A,Q | pair ref 2; extraLive [1,3] | 5 |
| testMissingWindowsReportedUnmatched | saved A,B,C; live B | pair index 1; unmatchedSaved [0,2] | 6 |
| testNonStandardLiveWindowsIgnored | saved A; live non-standard "A", standard "other" | pairs ref 2 by `.order`; the non-standard one is not in extraLive | 7 |
| testSavedSortedByOrderAndIndicesRefSavedArray | saved orders 1,0 | savedIndex [1,0] | PLAN 4.3 sort |
| testEmptyInputs | none | empty result | edge |

## Edge cases to read
Title pass uses saved `order`, not array position; `savedIndex` indexes the array passed in; saved/extra ordering is deterministic.
