# T4 test handoff: layout names and store

Branch `feat/t4-names-store`, PR #5. Sandbox has no Swift: verify from the exact-head CI log (job `ci`, macos-15).

## Setup (on a Mac, optional)
```
git fetch origin && git checkout feat/t4-names-store
swift format lint --strict --recursive Package.swift Sources Tests
swift test
```
Expected: lint silent; `Executed 69 tests, with 0 failures` (66 MacSpaceCoreTests + 3 MacSpaceCLITests). New in T4: 20 tests (5 `LayoutNameTests`, 15 `LayoutStoreTests`). Before T4 it was 49.

## Test cases
| AC | Test (file) | Input → expected |
|---|---|---|
| AC1 | `testValidNamesAreAccepted` (LayoutNameTests) | `work`, `Work-2.v1_final`, 100×`a`, `a`, `x.json`, `-dash`, `_u` accepted |
| AC1 | `testInvalidNamesAreRejected` | empty, 101 chars, `a/b`, `../x`, `.hidden`, `a b`, `é`, `~`, `a\b`, newline, NUL, `名前`, `a:b`, `a*b`, `..` all throw `LayoutNameError` |
| AC2 | `testSaveExistsLoadRoundTrip` | save → exists true → load equals saved layout |
| AC2 | `testSaveWithoutOverwriteThrowsAlreadyExistsAndLeavesFileUnchanged` | second save throws `alreadyExists(work)`; file bytes identical |
| AC2 | `testSaveWithOverwriteReplacesFile` | overwrite true: bytes change, load equals new layout |
| AC2 | `testDeleteThenLoadIsNotFound`, `testDeleteMissingThrowsNotFound` | `LayoutError.notFound(name)` |
| AC3 | `testListReturnsSortedListingsWithInvalidCarryingItsError` | 2 valid + invalid JSON + `.txt` → 3 listings `alpha, middle, zeta`; `middle` is `.failure(.malformedJSON)`; summaries have capturedAt, app count, window count |
| AC3 | `testListOfEmptyDirectoryIsEmpty`, `testListOfMissingDirectoryIsEmpty` | `[]` |
| AC4 | `testDefaultDirectoryUnderHome`, `testDefaultDirectoryHonorsEnvironment` | `<home>/Library/Application Support/macSpace/layouts`; env `MACSPACE_LAYOUTS_DIR=/tmp/l` → `/tmp/l` |
| Architect note | `testSavePropagatesCodecInvalidAndWritesNothing` | NaN frame → `save` throws `LayoutError.invalid`, no file written |
| Architect note | `testLoadSurfacesCodecErrorsUnchanged` | not-json → `malformedJSON`; schema 2 → `unsupportedSchemaVersion(found: 2, supported: 1)`; `{}` → `missingSchemaVersion` |

## Edge cases (also covered)
- Empty `MACSPACE_LAYOUTS_DIR` is ignored (`testDefaultDirectoryIgnoresEmptyEnvironmentValue`).
- Save creates a missing nested directory (`testSaveCreatesMissingDirectoryWithIntermediates`).
- A directory named `x.json` is neither a layout nor listed (`testExistsIsFalseForDirectoryWithJsonName`).

All tests use temporary directories (`UUID` under the temp dir, removed in tearDown); the real `~/Library` is never touched.

## Full suite
`swift test` → 69 tests, 0 failures. CI evidence: run 47908110266 (PR head at first push).
