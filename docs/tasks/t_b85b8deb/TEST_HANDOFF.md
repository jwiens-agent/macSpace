# T3 test handoff: System protocols and fakes

Branch `feat/t3-protocols-fakes`, PR #6. Code head with green CI: `d703dbc` (ci run 47909594012). Later commits only touch `docs/`.

## Setup
The sandbox has no Swift. Judge from the exact-head CI log, and read the code.
```sh
git fetch origin && git checkout feat/t3-protocols-fakes
gh run list --branch feat/t3-protocols-fakes --limit 3
gh run view 47909594012 --log | grep -E "FakesTests.*passed|Executed [0-9]+ tests"
```
On a Mac: `swift format lint --strict --recursive Package.swift Sources Tests && swift build --build-tests && swift test`.

## Full suite
`swift test` → **72 tests, 0 failures** (49 from T1/T2 plus 23 new in `FakesTests`). CI log line: `Executed 72 tests, with 0 failures`.

## Test cases (all in `Tests/MacSpaceCoreTests/FakesTests.swift`)
| AC | What | Test(s) | Expected |
|---|---|---|---|
| AC1 | Public API matches PLAN section 3 | read `Sources/MacSpaceCore/System/SystemProtocols.swift` against section 3, signature by signature | identical names/signatures; deviations listed in the PR body (only: public memberwise inits added, and `LiveWindow`/`RunningApp` etc. are structs with the listed fields) |
| AC2 | `SystemServices.unavailable` | `testUnavailableReportsNothingAndNoPermission`, `testUnavailableThrowsNotImplementedForEveryOtherCall`, `testUnavailableClockMovesForward` | no displays/apps/z-order, `locateApp` nil, `accessibilityTrusted()` false; launch, setHidden, activate, windows(of:), frame(of:), setPosition, setSize, setMinimized, setFullScreen, raise all throw `.notImplemented`; the clock works |
| AC3a | Launch → windows only after K sleeps | `testLaunchedAppWindowsAppearOnlyAfterKSleeps` (K=3: none after 0, 2 sleeps; present after 3), `testZeroDelayShowsWindowsImmediately`, `testFakeConvenienceInitializerWiresClockToWindowSystem` (K=2), `testFakeServicesShareOneSetOfFakes` (K=1) | as described |
| AC3b | Operation log in call order | `testOperationLogRecordsCallsInOrderAndAppliesThem` | log equals the five calls in order; state applied (position, size, minimized, fullScreen, raise reorders) |
| AC3c | Injected failure only for one ref | `testInjectedFailureThrowsOnlyForThatRef`, `testInjectedFailureCanBeLimitedToNCalls` | other ref succeeds; failed ref unchanged; failed calls still logged; `times: 2` fails twice then succeeds |
| AC3d | Size clamp visible via `frame(of:)` | `testMinimumSizeClampIsVisibleThroughFrame`, `testIgnoredPositionLeavesFrameUnchanged` | width 300→600 clamped, height 700 kept, log keeps the requested size; ignored position leaves frame unchanged |
| AC4 | TestSupport not used by product code | inspect `Package.swift` | `MacSpaceTestSupport` appears only in the two test targets' dependencies, not in `MacSpaceCLI`, `MacSpaceSystem` or `macspace` |
| extra | workspace, permissions, z-order, builder | `testLocateAppPrefersBundleIdThenPathThenNil`, `testLaunchLogAndInjectedLaunchFailure`, `testSetHiddenAndActivate`, `testRelaunchGivesEachLaunchFreshRefs`, `testFakePermissions`, `testFrontToBackFramesFollowsRaiseAndSkipsMinimized`, `testWindowListErrorIsPerPid`, `testUnknownWindowIsGone`, `testLayoutBuilderProducesAValidRoundTrippingLayout`, `testSingleDisplayPreset` | all pass |

## Edge cases and failure paths
- `LayoutCodec.encode` is `throws` (architect note): `LayoutBuilder.encoded()` is `throws` and tests call it with `try`.
- Unknown pid for setHidden/activate → `.appNotRunning(pid)`. Operation on a ref that never existed → `.windowGone(ref)`.
- Launching a path that is not installed → `.launchFailed`.
- Scope: `git diff --name-only main` should list only `SystemProtocols.swift`, `Fakes.swift`, `LayoutBuilder.swift`, `FakesTests.swift`, the deleted `Placeholder.swift` and `docs/tasks/t_b85b8deb/`. Nothing of T4 or T5.
