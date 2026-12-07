# T3 owner guide: System protocols and fakes

## What changed and why
macSpace talks to macOS through five small interfaces (displays, running apps, windows, permissions, clock). This task writes those interfaces exactly as PLAN section 3 says, and a set of **fake** versions that behave like a Mac but run in memory. Every later task (capture, restore, the CLI) can then be tested on any machine, including GitHub's, without real windows or permissions. Nothing user-visible changes: there is still no real save or restore.

`SystemServices.unavailable` is the stand-in the app uses until the real Mac code arrives in T13: it reports no displays and no apps, says Accessibility is not granted, and every action fails with "not implemented".

## How to run it on the Mac
```sh
git checkout feat/t3-protocols-fakes
swift test
```
Expected: `Executed 72 tests, with 0 failures`. `swift run macspace --version` still prints `0.1.0`.

## Manual checks
1. `swift test --filter FakesTests` → 23 tests pass.
2. `swift test --filter testLaunchedAppWindowsAppearOnlyAfterKSleeps` → passes: a launched app shows no windows until the fake clock has slept 3 times.
3. `swift test --filter testMinimumSizeClampIsVisibleThroughFrame` → passes: asking for a size below an app's minimum gets clamped, as a real app would.
4. The CI run on the PR is green (macOS 15).

## Files worth reading, in order
1. `Sources/MacSpaceCore/System/SystemProtocols.swift`: the interfaces, error type and `SystemServices` (with `.unavailable`).
2. `Sources/MacSpaceTestSupport/Fakes.swift`: the fakes: `FakeClock`, `FakeWindowSystem` (records every call, can fail or clamp), `FakeWorkspace` (launch delay), `FakeSystem` and `SystemServices.fake(...)`.
3. `Sources/MacSpaceTestSupport/LayoutBuilder.swift`: short way to build a valid layout in tests.
4. `Tests/MacSpaceCoreTests/FakesTests.swift`: the 23 tests.

## Known limits
- The fakes are only as faithful as the scenarios they script; the real Mac behaviour is checked by you in T13/T14.
- Not tested: the real `Clock.sleep` beyond "time does not go backwards" (the `unavailable` clock uses `Thread.sleep`).
- The Swift toolchain was not available in the developer sandbox; CI is the evidence.
