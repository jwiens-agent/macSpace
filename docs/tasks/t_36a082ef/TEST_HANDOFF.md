# T2 test handoff (card t_36a082ef)

Branch/PR branch: `feat/t2-layout-model`. Verify from exact-head CI logs (macos-15 `ci` job). The dev sandbox had no Swift, so nothing was compiled locally: CI is the first compile.

## Setup (on a Mac, optional)
```
git fetch origin && git checkout feat/t2-layout-model
swift format lint --strict --recursive Package.swift Sources Tests
swift build 2>&1 | grep -i warning   # expect no output
swift test
```

## Full suite
`swift test` expects **49 tests, 0 failures**: MacSpaceCoreTests 46 (GeometryTests 14, LayoutCodecTests 31, SmokeTests 1), MacSpaceCLITests 3.

## Test cases by acceptance criterion
| AC | Tests (LayoutCodecTests unless noted) | Expected |
|---|---|---|
| 1 round trip, byte-stable | `testEveryValidFixtureDecodes`, `testValidFixtureDirectoryIsFullyCovered` (7 valid fixtures incl. `unknown-keys.json`), `testRoundTripIsEqualAndByteStable`, `testFractionalFramesSurviveRoundTrip` (1280.5, 1400.25, 140.75), `testHostileStringsSurviveRoundTrip` | decode OK; decode(encode(x)) == x; encode(decode(encode(x))) == encode(x) |
| 2 invalid fixtures | `testInvalidFixturesThrowSpecificCases` (table fixture → case), `testInvalidFixtureDirectoryIsFullyCovered` (11 files), `testNewerSchemaMessage` | newer-schema → `unsupportedSchemaVersion(found: 2, supported: 1)`, message contains "Upgrade macspace"; zero-schema → `(0, 1)`; missing-schema → `missingSchemaVersion`; not-json → `malformedJSON`; the other 6 → `invalid` with a specific substring |
| 3 unknown keys | `testUnknownKeysAtEveryLevelAreIgnored`, `testFixtureReallyHasUnknownKeysAtEveryLevel` | `unknown-keys.json` (extras at top, display, rect, app, window incl. `contents`) decodes equal to `two-displays.json` |
| 4 encoding format | `testEncodedKeysAreSortedAndCamelCase`, `testCapturedAtIsISO8601WholeSecondsUTC`, `testCapturedAtKnownValue`, `testNilBundleFieldsAreOmittedNotNull` | keys in sorted order, camelCase, `"capturedAt" : "2026-12-07T16:15:02Z"`, fractional input truncated |
| 5 geometry | GeometryTests (14) | area, center, intersection (overlap, contained, none, touching edge, display above primary with negative y), flippedFromCocoa (incl. negative y, inverse), isClose (inside, outside, boundary) |

## Edge cases / failure paths
- `testVersionIsCheckedBeforeFullDecode`: a v2 file with a body that is not v1 still gives the version error.
- `testNonIntegerSchemaVersionIsMissing`: `"1"`, `1.5`, `true` → `missingSchemaVersion`.
- `testTopLevelNonObjectIsMalformed`, `testEmptyDataIsMalformed`.
- Semantic: empty displays, duplicate display id, scale ≤ 0, negative order, bundleId-only / path-only apps valid, empty window list kept.

## Notes for the tester
- Mapping chosen where PLAN is silent: a missing required key (e.g. `displays`) is `.invalid("<name>: missing required key 'displays'")`; `schemaVersion: 0` is `unsupportedSchemaVersion(found: 0, supported: 1)` with message "unknown schema version 0".
- Frame checks (width/height > 0) apply to display `frame`/`visibleFrame` and window `frame`/`relativeFrame`.
- Fixtures were generated with a throwaway script (not committed); they use whole-second dates.
