# T5 Display mapping: test handoff

Branch `feat/t5-display-mapping`, PR #7. The sandbox has no Swift, so CI (`ci` job, macos-15) is authoritative.

## Setup (on a Mac with Xcode)
    git fetch origin && git checkout feat/t5-display-mapping
    swift test --filter DisplayMapperTests
    swift test            # full suite
    swift format lint --strict --recursive Sources Tests

## Expected
- `DisplayMapperTests`: 15 tests, 0 failures. Full suite: 64 tests, 0 failures (49 existing + 15 new).

## Cases (all in Tests/MacSpaceCoreTests/DisplayMapperTests.swift)
| AC | Test | Input -> expected |
|---|---|---|
| 1 | testSameDisplayFrameUnchangedIncludingPartlyOffScreen | same display, frame (-300,700,900,400) -> identical |
| 2 | testSameIdArrangementMovedTranslates | origin (1512,-200) -> (1000,300), frame (1600,-100,800,600) -> (1088,400,800,600) |
| 3 | testSameIdResolutionChangedScales | 2000x1000 -> 1000x500, (500,200,1000,400) -> (250,100,500,200) |
| 4 | testIdMissingSameNameMapsByName, testSameNamePrefersSameSizeThenFirst, testSameIdWinsOverSameName | reason sameName; same-size preferred, else first; sameId beats name |
| 5 | testMissingDisplayFallsBackToMain, testWorkedNumericExampleScalesToDifferentResolutionMain, testRoundsToNearestPoint | worked example below |
| 6 | testClampShrinksOversizedFrames, testClampMovesFramesOffEachEdgeInside, testClampOnDisplaysAtNegativeCoordinates, testMapToDisplayAtNegativeCoordinates | |
| 7 | testMappedFramesAlwaysInsideTargetVisibleFrame | 3 targets x 11 frames = 33 cases, all inside target visibleFrame |
| edge | testEmptyConnectedDisplaysMapsToSelfAndNoMainUsesFirst | empty list -> saved itself; no main -> first |

Worked example (recompute by hand): saved visible (0,38,1600,900), target main visible (10,25,1920,1080), window (100,138,800,450). Scale 1.2 both axes. x'=10+100*1.2=130, y'=25+(138-38)*1.2=145, w'=960, h'=540. Result (130,145,960,540).

## Edge cases
- Zero-width saved visible frame does not divide by zero (falls back to clamp only).
- Rounding is to nearest, ties away from zero (`.rounded()`).
