# T6 Window matching: owner guide

## What and why
`WindowMatcher.match(saved:live:)` decides which live window of an app corresponds to each saved window, so restore knows what to move. Pass 1 pairs identical non-empty titles; pass 2 pairs what is left by order. Untitled windows are matched by order only (Q4). Unpaired live windows are listed in `extraLive` and never touched; unpaired saved windows go to `unmatchedSaved`. Non-standard live windows (palettes, sheets) are ignored. It is pure logic, with no UI.

## Run it
    swift test --filter WindowMatcherTests   # 9 tests pass
    swift test                               # whole suite: 101 tests pass

## Manual checks
1. Run the filter command above: expect "Executed 9 tests, with 0 failures".
2. Open the PR's `ci` run: expect green, including the format lint step.

## Files to read, in order
1. `Sources/MacSpaceCore/Restore/WindowMatcher.swift`: the two passes and result types.
2. `Tests/MacSpaceCoreTests/WindowMatcherTests.swift`: one test per acceptance criterion.

## Limits
Not wired into restore yet (T8 does that). Written without a local Swift compiler, so CI is the first compile.

## CI evidence
`ci` run 47913987068 (macos-15) green on the code commit: format lint passed, `WindowMatcherTests` Executed 9 tests, 0 failures; full suite Executed 101 tests, 0 failures. Later pushes only touch docs/tasks/.
