# T5 Display mapping: test report (tester)

No Swift in the sandbox; verified from CI logs of run 47912242547 (ci, success, head e6492cf, the last commit touching code) and by hand against PLAN 4.2.
Head a308da5 differs from e6492cf only in docs/tasks/t_6f7509b0/ (OWNER_GUIDE.md, TEST_HANDOFF.md).

## Cases (all pass in the CI log, 15 DisplayMapperTests, 0 failures)
| AC | Tests | Result |
|---|---|---|
| 1 same display unchanged, partly off-screen | testSameDisplayFrameUnchangedIncludingPartlyOffScreen | pass |
| 2 same id, arrangement moved | testSameIdArrangementMovedTranslates | pass |
| 3 same id, resolution changed | testSameIdResolutionChangedScales | pass |
| 4 name mapping, same-size preference | testIdMissingSameNameMapsByName, testSameNamePrefersSameSizeThenFirst, testSameIdWinsOverSameName | pass |
| 5 main fallback, worked example | testMissingDisplayFallsBackToMain, testWorkedNumericExampleScalesToDifferentResolutionMain, testRoundsToNearestPoint | pass |
| 6 clamping, negative coordinates | testClampShrinksOversizedFrames, testClampMovesFramesOffEachEdgeInside, testClampOnDisplaysAtNegativeCoordinates, testMapToDisplayAtNegativeCoordinates | pass |
| 7 inside target visibleFrame, table of 33 | testMappedFramesAlwaysInsideTargetVisibleFrame | pass |
| edge | testEmptyConnectedDisplaysMapsToSelfAndNoMainUsesFirst | pass |

## Full suite
`Executed 64 tests, with 0 failures` (49 existing + 15 new). Lint step (`swift format lint --strict`) passed.

## Hand recomputation against PLAN 4.2
- Worked example: s=(0,38,1600,900), t=(10,25,1920,1080), scale 1.2. Window (100,138,800,450): x'=10+120=130, y'=25+100*1.2=145, w'=960, h'=540. Clamp: no change. Matches the handoff.
- Moved arrangement: shift (-512,+500): (1600,-100)->(1088,400). Matches.
- Resolution halved: (500,200,1000,400) -> (250,100,500,200). Matches.
- I read DisplayMapper.swift: it implements the 4.2 target order, equal-visibleFrame early return, formulas, rounding and clamp as written.

## Tester additions
No extra tests added; every criterion is covered.

## Uncovered criteria
None.

## Handoff notes
Accurate. `mapFrame` takes DisplayInfo for from/to (PLAN left types open), which is acceptable.
