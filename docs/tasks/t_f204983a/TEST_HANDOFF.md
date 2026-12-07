# T7 Capture assembly and service: test handoff

Branch `feat/t7-capture`. Files: `Sources/MacSpaceCore/Capture/LayoutAssembler.swift`, `Sources/MacSpaceCore/Capture/CaptureService.swift`, `Tests/MacSpaceCoreTests/CaptureTests.swift`.

## Setup (macOS with Xcode/Swift, or CI)
```
git fetch origin && git checkout feat/t7-capture
swift format lint --strict --recursive Package.swift Sources Tests   # expect no output
swift build --build-tests
swift test --skip-build
```
Expected: **119 tests, 0 failures** (92 existing + 27 new in `CaptureTests`). Run only the new ones: `swift test --filter CaptureTests` (27 tests). CI (`ci` job on macos-15) is authoritative; the developer also ran the suite on Linux, Swift 6.0.3 (119 pass, lint clean).

## Test cases by acceptance criterion (all in `CaptureTests`)
| AC | Test names | Expected |
|---|---|---|
| 1 | `testNonRegularAppsAreExcluded`, `testNonStandardAndZeroSizeWindowsAreExcluded`, `testRegularAppWithoutWindowsIsIncludedWithMetadata`, `testWindowStateAndTitleAreCopied` | Non-regular apps, non-standard and zero width/height windows are dropped; a regular app with no windows is kept with its name, bundle id, path and hidden flag. |
| 2 | `testWindowSpanningTwoDisplaysGoesToLargerOverlap`, `testOverlapTieGoesToEarlierDisplay`, `testOffScreenWindowGoesToMainDisplay`, `testOffScreenFallsBackToMainEvenWhenMainIsNotFirst`, `testRelativeFrameOnDisplayAtNegativeCoordinates`, `testRelativeFrameOnMainDisplayEqualsFrame` | Larger overlap wins (both directions); tie goes to the earlier display; no overlap goes to the main display; for a display at origin (-1200,-100) a window at (-1100,-50) has relativeFrame (100,50). |
| 3 | `testZOrderEntriesOrderMatchedWindowsAcrossApps`, `testZOrderMatchesWithinOnePoint`, `testZOrderDoesNotMatchBeyondOnePointOrOtherPid`, `testIdenticalFramesAreClaimedOnePerEntryInAXOrder`, `testMinimizedAndUnlistedWindowsFollowInAppThenAXOrder`, `testMinimizedWindowDoesNotStealAZOrderEntry`, `testOrderIsContiguousFromZeroWhenZOrderHasUnknownEntries`, `testOrdersAreExactlyZeroToNMinusOne` | Matched windows ordered by z-order; minimized/unlisted follow in app order then AX order; orders are exactly 0…n-1. |
| 4 | `testCapturedAtIsTruncatedToWholeSeconds`, `testSchemaVersionIsOneAndVersionIsGiven` | 1_700_000_000.987 becomes 1_700_000_000; schemaVersion 1; macspaceVersion is the passed string. |
| 5 | `testAssembledLayoutPassesCodecValidationAndRoundTripsWithFractionalDate`, `testLayoutWithNoAppsPassesCodecValidation`, `testCaptureRoundTripsThroughCodec` | `try LayoutCodec.encode` then `decode` succeeds and equals the layout, even with a fractional input date (architect note: `.iso8601` drops fractions, truncation makes `Layout ==` round-trip). |
| 6 | `testOneAppWindowListErrorDoesNotAbortCapture`, `testCaptureWithPermissionDeniedErrorOnWindowListStillSucceeds` | The app whose `windows(of:)` throws is kept with no windows; other apps are unaffected. |
| service | `testCaptureThrowsPermissionDeniedWithoutAccessibility`, `testCaptureReadsProvidersAndAssembles` | `SystemError.permissionDenied` when not trusted; otherwise providers are read and assembled with `MacSpaceVersion.current`. |

## Edge cases and judgement calls to check
- A minimized window is never claimed by a z-order entry (it cannot be on screen). PLAN 4.1 rule 3 does not say this; it stops a minimized window with the same frame as a visible one from stealing its slot (`testMinimizedWindowDoesNotStealAZOrderEntry`). Flag if you disagree.
- Non-regular apps are not queried for windows in `CaptureService`.
- With zero displays, `displayId` is `""` (the codec would reject such a layout anyway). Not reachable with a real system.
- No other files touched; `swift format lint --strict` must stay clean.
