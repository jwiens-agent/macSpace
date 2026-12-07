# T5 Display mapping: owner guide

## What and why
`DisplayMapper` decides which connected display a saved display should land on, and converts a saved window frame to the new display. It is pure logic (no macOS calls), used later by the restore planner (T8). Rules are PLAN section 4.2: same id, then same name (preferring the same size), then the main display. If the visible frames are equal the frame is returned untouched; otherwise it is scaled proportionally, rounded, and clamped inside the target's visible area.

## Run it
    swift test --filter DisplayMapperTests
Expect 15 tests passing. Full suite: 64 tests. (CI on the PR runs this automatically.)

## Manual checks
1. Open `DisplayMapperTests.swift`, find `testWorkedNumericExampleScalesToDifferentResolutionMain`. Expect (100,138,800,450) to become (130,145,960,540); do the arithmetic from the comment.
2. Look at `testSameDisplayFrameUnchangedIncludingPartlyOffScreen`: an off-screen frame is deliberately not moved when nothing changed (Q5).
3. Check the PR's CI run is green.

## Files to read, in order
1. `Sources/MacSpaceCore/Restore/DisplayMapper.swift`: the whole implementation (about 70 lines).
2. `Tests/MacSpaceCoreTests/DisplayMapperTests.swift`: tests grouped by acceptance criterion.

## Limits
- `mapFrame` takes `DisplayInfo` values for `from`/`to` (PLAN did not fix the parameter types). With no connected displays, a saved display maps to itself; with no main display the first connected one is used.
- Only exercised by unit tests; nothing calls it yet (T8 will).
