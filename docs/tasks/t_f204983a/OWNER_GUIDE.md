# T7 Capture assembly and service: owner guide

## What changed and why
macSpace can now turn "what is on screen" into a saved `Layout`. `LayoutAssembler` is a pure function: it takes displays, running apps with their windows, and the front-to-back window list, and builds the layout (drops helper apps and panels, picks each window's display, numbers the windows front to back, and truncates the capture time to whole seconds so the JSON file reads back identically). `CaptureService` gathers that input from the system interfaces and refuses to run without Accessibility permission. If one app cannot list its windows, it is still saved, just without windows. Nothing here touches the real Mac yet (that is T13); it is tested with fakes.

## How to run it
No visible behaviour yet: this is library code that the `save` command (T11) will call. On the Mac:
```
cd macSpace && git checkout feat/t7-capture
swift test --filter CaptureTests
swift test
```
## Manual checks
1. `swift test --filter CaptureTests` -> "Executed 27 tests, with 0 failures".
2. `swift test` -> 119 tests, 0 failures.
3. `swift format lint --strict --recursive Package.swift Sources Tests` -> no output.
4. Open `Tests/MacSpaceCoreTests/CaptureTests.swift`; `testRelativeFrameOnDisplayAtNegativeCoordinates` shows a window on a display left of the main one getting a correct relative position.

## Files worth reading, in order
1. `Sources/MacSpaceCore/Capture/LayoutAssembler.swift`: the four rules of PLAN 4.1.
2. `Sources/MacSpaceCore/Capture/CaptureService.swift`: permission check, per-app error skip, hand-off to the assembler.
3. `Tests/MacSpaceCoreTests/CaptureTests.swift`: one group per acceptance criterion.

## Known limits
- One small addition to PLAN 4.1: minimized windows are not matched to z-order entries (they are not on screen).
- Untested against a real Mac (T13/T15). Developer ran tests on Linux Swift 6.0.3; the macOS `ci` job on the PR head is authoritative.
