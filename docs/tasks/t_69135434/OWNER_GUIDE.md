# T8 Owner guide: Restore planner and plan rendering

## What changed and why
macSpace now has the "brain" of restore: given a saved layout and what is on the Mac right now (displays, running apps, their windows),
`RestorePlanner.plan` produces a `RestorePlan`: where each saved window should go, which apps need launching or are not installed, and
one ordered list of actions (launch, unhide, place, minimize, full screen, raise, hide). `plan.render()` turns it into text. The dry-run
command (T11) will print that text, and the executor (T9) will perform exactly that action list, so a dry run always shows what a real restore does.
Nothing here touches the real windows: it is pure logic, tested with fake data.

## How to run it on the Mac
```
git fetch origin && git checkout feat/t8-restore-planner
swift test --filter RestorePlannerTests
```
Expected: 17 tests pass. There is no new command yet, so there is nothing to see in the terminal until T11 adds `restore --dry-run`.

## Manual checks
1. `swift test --filter RestorePlannerTests` -> "Executed 17 tests, with 0 failures".
2. Open `Tests/MacSpaceCoreTests/RestorePlannerTests.swift`, find `testRenderGolden`: the quoted text is what a dry run will look like
   (displays and how they were mapped, each app and window with its status, then the numbered actions). Check it reads sensibly.
3. Find `testFullActionListFollowsPlanOrder`: the action list should match the order in docs/PLAN.md section 4.4.

## Files worth reading, in order
1. `Sources/MacSpaceCore/Restore/RestorePlan.swift`: the plan types and `render()` text.
2. `Sources/MacSpaceCore/Restore/RestorePlanner.swift`: app status, window matching and mapping, and the seven-step action order.
3. `Tests/MacSpaceCoreTests/RestorePlannerTests.swift`: 17 tests, one group per acceptance criterion.

## Known limits
- Live behaviour (real windows) is not tested here; that is T13/T14.
- Windows of an app that still has to be launched get no place actions yet; the executor re-plans after the launch (PLAN 4.5).
- `render()` shows pids and paths, so its text differs between machines, but is the same for the same input.
- A frame whose display is unchanged is restored as saved with no clamping (PLAN Q5, kept as merged).
