# T13 test handoff: live system layer, capture side, and doctor

Card: t_5f8109b3. Branch: `feat/t13-live-capture`. PR: #15 (draft).

**Read this first.** This sandbox has no macOS. The live code (`Sources/MacSpaceSystem`) compiles and its pure parts are
tested only on the GitHub Actions `macos-15` runner. **Live behaviour (real displays, real windows, real permissions) is
unverified here. It is checked by the owner with Checklist T13 in `docs/OWNER_GUIDE.md`.** Say so in your report.

## Setup

```sh
git fetch origin
git checkout feat/t13-live-capture
git log -1 --format=%H
gh pr view 15 --json headRefOid,isDraft
```

The two SHAs must match.

## CI evidence (the main check)

Find the `ci` run on the final head:

```sh
gh run list --branch feat/t13-live-capture --limit 5
gh run view <run-id> --log | grep -E "Executed [0-9]+ tests|No warnings in Sources or Tests|Purity check passed"
```

Expected: job `ci` green; `Purity check passed`; `No warnings in Sources or Tests`;
`Executed 264 tests, with 0 failures`. The last code change is commit bffa7c9 (run 47951307585, green). Commits after it
change only `README.md` and `docs/**`, which CI skips by design (`paths-ignore`). Confirm with
`git diff --name-only bffa7c9 HEAD` (only `README.md` and `docs/...`).

Full suite locally on a Mac (optional): `swift test` -> 301 tests on the merged head db9621b (run 47954168554), 0 failures (264 pre-merge: 257 existing + 7 new in
`MacSpaceSystemTests`).

## Code review cases (PLAN T13 build line, API by API)

Open `Sources/MacSpaceSystem/` and check each:

| # | File | What to find | Criterion |
|---|---|---|---|
| 1 | `ScreenDisplayProvider.swift` | `NSScreen.screens`; id from `deviceDescription["NSScreenNumber"]`; `frame` = `CGDisplayBounds`; `visibleFrame` = NSScreen `visibleFrame` run through `Rect.flippedFromCocoa(primaryHeight:)`, primary = screen with origin (0,0); `id` = `CGDisplayCreateUUIDFromDisplayID` string; `name` = `localizedName`; `scale` = `backingScaleFactor`; `isMain` = `CGDisplayIsMain`; `NSApplication.shared` touched only when `NSScreen.screens` is empty | AC1 |
| 2 | `WorkspaceAppProvider.swift` | `runningApplications` mapped to `RunningApp` with `activationPolicy == .regular`, `localizedName`, `bundleIdentifier`, `bundleURL?.path`, `isHidden`; `locateApp` uses `urlForApplication(withBundleIdentifier:)` then `fileExists`; `launch`, `setHidden`, `activate` throw `.notImplemented` | AC1 |
| 3 | `AXWindowSystem.swift` | `AXUIElementCreateApplication`; `AXUIElementSetMessagingTimeout(app, 1.0)`; `kAXWindowsAttribute`; title, position, size, subrole == `kAXStandardWindowSubrole`, `kAXMinimizedAttribute`, `"AXFullScreen"`; ref registry; `frame(of:)`; `frontToBackFrames` uses `CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)`, layer 0, reads only pid and bounds (no `kCGWindowName`); `.apiDisabled` -> `.permissionDenied`; `.invalidUIElement` -> `.appNotRunning`/`.windowGone`; five write methods throw `.notImplemented`; no private API | AC1 |
| 4 | `LivePermissionChecker.swift` | `AXIsProcessTrustedWithOptions` with the prompt option `false`; `AEDeterminePermissionToAutomateTarget(..., false)`; 0 -> granted, -1743 -> denied, -1744 -> notDetermined, else unknown | AC1 |
| 5 | `RunLoopClock.swift` | `sleep` spins the run loop (D4); `now` monotonic | AC1 |
| 6 | `LiveServices.swift`, `Sources/macspace/main.swift` | `LiveServices.make()` wires all five services; `main.swift` uses it instead of `.unavailable` | AC1 |
| 7 | all of `MacSpaceSystem` | No branching beyond error mapping and attribute decoding; nothing duplicated from Core (no assembler, matcher or mapper logic) | AC1 |

Also check that `Sources/MacSpaceCore`, `Sources/MacSpaceCLI`, `Sources/MacSpaceTestSupport` are unchanged
(`git diff --stat main -- Sources/MacSpaceCore Sources/MacSpaceCLI Sources/MacSpaceTestSupport` prints nothing) and that
none of the T12 files are touched (`git diff --name-only main` lists no Export file, export test, fixture or
`CLIFrameworkTests.swift`).

Allowed extra edits, to confirm and accept: `Package.swift` gains a test target `MacSpaceSystemTests` (no new
dependency; the executable already depended on `MacSpaceSystem`); `README.md` gains a Permissions section and its
placeholder line about the live layer (line 49) is corrected.

## Unit tests (new, `Tests/MacSpaceSystemTests/LiveSystemTests.swift`, 7 tests)

| Test | Expect |
|---|---|
| `testWindowWriteMethodsAreNotImplemented` | setPosition, setSize, setMinimized, setFullScreen, raise each throw `.notImplemented` |
| `testWorkspaceWriteMethodsAreNotImplemented` | launch, setHidden, activate each throw `.notImplemented` |
| `testFrameOfUnknownWindowIsWindowGone` | `frame(of:)` on an unknown ref throws `.windowGone(ref)` |
| `testLiveServicesWiresEveryWriteMethodToNotImplemented` | `LiveServices.make()` services throw `.notImplemented` for launch and raise |
| `testLocateAppFindsNothingWithoutIdOrPath` | `locateApp(nil, nil)` and a missing path return nil |
| `testRunLoopClockSleepsAtLeastTheRequestedTime` | `sleep(0.2)` takes at least 0.19 s and under 5 s |
| `testRunLoopClockSleepZeroReturns` | `sleep(0)` returns |

The tests need no permission, window or display. Display, app and AX reads are not unit-tested (they need a real
session); that is what Checklist T13 is for.

## Architect requirements to verify

1. Invalid snapshots are errors and never saved. Already implemented and tested in Core/CLI (`SaveCommand`, T11); T13
   passes provider data through unchanged and drops no regular app. The behaviour for the user is documented in
   `docs/OWNER_GUIDE.md` ("What you see when the Mac reports something odd") and the README Permissions section.
   Check the CLI tests that cover it: `grep -n "not a valid layout\|cannot save" Tests/MacSpaceCLITests/SaveCommandTests.swift`.
2. `AXUIElementSetMessagingTimeout(app, 1.0)` is set in `windows(of:)`; the wall-clock check (a frozen app) is
   Checklist T13 steps 18-21.
3. `LayoutCodec.encode` throws; `SaveCommand` handles it (T11, unchanged).

## Checklist T13 coverage (AC2)

Open `docs/OWNER_GUIDE.md`, section "Checklist T13 (capture)". Confirm it has, with concrete commands and expected
results: doctor without permission (steps 2-4: exit 2, instructions); doctor with permission (5-7: exit 0, Screen
Recording not required); save with at least 3 apps across 2 monitors (8-10); the file at the documented path (11);
show: both displays with names and frames, window on right display, titles without Screen Recording, minimized /
hidden / full-screen flags, z-order frontmost = 0 (12); save again without `--force` exit 1 (14); list (15);
restore --dry-run plan (16-17); the frozen-app timing (18-21); and a pass/fail table.

## Edge cases to think about

- A window whose position or size cannot be read is left out (documented in `AXWindowSystem.liveWindow`).
- No screens, or `CGDisplayCreateUUIDFromDisplayID` returns nil: the display is left out, so the snapshot may fail
  validation and `save` reports `cannot save: ...` (exit 1). Nothing is invented.
- `automationState` returns `.unknown` for any status other than 0, -1743, -1744 (for example -600 when System Events is
  not running).
