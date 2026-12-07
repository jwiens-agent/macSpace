# T2: Layout model, geometry and JSON codec: owner guide

## What changed and why
macSpace now has its data model: `Rect` (own geometry type, no CoreGraphics), `Layout`/`DisplayInfo`/`AppEntry`/`WindowEntry`, and `LayoutCodec`, which turns a layout into pretty, sorted-key JSON and back. Decoding checks the schema version first (so a newer file says "Upgrade macspace" instead of a confusing error), then decodes, then applies the semantic rules from PLAN section 2 (one main display, unique ids, positive sizes, windows on known displays, unique window order, apps with a bundle id or path). Everything is Foundation-only. Later tasks (store, restore, export) build on this.

## How to run it on the Mac
```
git checkout feat/t2-layout-model
swift test
```
Expected: 49 tests, 0 failures. There is no user-visible CLI change yet; `swift run macspace --version` still prints `0.1.0`.

## Manual checks
1. `swift test --filter GeometryTests` → 14 tests pass.
2. `swift test --filter LayoutCodecTests` → 31 tests pass.
3. Open `Tests/MacSpaceCoreTests/Fixtures/layouts/invalid/newer-schema.json`, confirm `"schemaVersion": 2`; the test `testNewerSchemaMessage` checks the "Upgrade macspace" message.
4. Edit `valid/two-displays.json` by hand (e.g. add `"foo": 1` anywhere); `swift test --filter testRoundTrip` still passes (unknown keys are ignored). Revert afterwards.
5. Change `"isMain": true` to `false` in a copy of a valid fixture: decode must fail ("exactly one display must be main").

## Files worth reading, in order
1. `Sources/MacSpaceCore/Model/Geometry.swift`: `Rect` and helpers.
2. `Sources/MacSpaceCore/Model/Layout.swift`: the model structs.
3. `Sources/MacSpaceCore/Persistence/LayoutCodec.swift`: `LayoutError`, encode, three-stage decode.
4. `Tests/MacSpaceCoreTests/LayoutCodecTests.swift` and `GeometryTests.swift`: the tests by acceptance criterion.
5. `Tests/MacSpaceCoreTests/Fixtures/layouts/`: 7 valid and 11 invalid sample files.

## Known limits
- Written without a Swift compiler in the sandbox: first compile and `swift format` run happen in CI, so style/compile fixes may follow in later commits.
- `capturedAt` is stored to whole seconds; fractions are dropped on encode.
- Missing required keys map to `LayoutError.invalid`, since PLAN has no separate case.
- Not tested: reading from disk (that is T4).
