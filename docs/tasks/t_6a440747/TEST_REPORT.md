# T4 test report (tester)

Sandbox has no Swift; verification is from exact-head CI logs plus reading the tests against each AC. No tester tests were added (the 20 developer tests cover every AC).

Commands: `gh pr view 5 --json headRefOid,isDraft`, `gh pr checks 5`, `gh run view 47908592354 --log` (head fad88fc), `git diff --name-only 02691bc HEAD`.

## CI on head fad88fc (run 47908592354, job `ci`: pass, 34s)
Lint (`swift format lint --strict`), purity check, build with warnings as errors, and tests all passed. `Executed 69 tests, with 0 failures` (66 core + 3 CLI), 20 new: 5 LayoutNameTests, 15 LayoutStoreTests, all listed as passed in the log.

## Cases
| AC | Test | Result |
|---|---|---|
| AC1 valid/invalid names | testValidNamesAreAccepted, testInvalidNamesAreRejected (plus FileName, Hashable, messages) | pass |
| AC2 save/exists/load | testSaveExistsLoadRoundTrip | pass |
| AC2 no overwrite -> alreadyExists, file unchanged | testSaveWithoutOverwriteThrowsAlreadyExistsAndLeavesFileUnchanged | pass |
| AC2 overwrite replaces | testSaveWithOverwriteReplacesFile | pass |
| AC2 delete -> notFound; delete missing | testDeleteThenLoadIsNotFound, testDeleteMissingThrowsNotFound | pass |
| AC3 list sorted, invalid carries error, .txt ignored | testListReturnsSortedListingsWithInvalidCarryingItsError | pass |
| AC3 empty/missing dir -> [] | testListOfEmptyDirectoryIsEmpty, testListOfMissingDirectoryIsEmpty | pass |
| AC4 defaultDirectory | testDefaultDirectoryUnderHome, ...HonorsEnvironment, ...IgnoresEmptyEnvironmentValue | pass |
| Architect note: save propagates LayoutError.invalid | testSavePropagatesCodecInvalidAndWritesNothing | pass |
| Architect note: load surfaces codec errors unchanged | testLoadSurfacesCodecErrorsUnchanged | pass |
| Extras | testSaveCreatesMissingDirectoryWithIntermediates, testExistsIsFalseForDirectoryWithJsonName | pass |

Full suite: 69 tests, 0 failures. Uncovered criteria: none.

## Scope and notes
- Changed files vs main are exactly the PLAN T4 Files line plus docs/tasks/t_6a440747/.
- Handoff: accurate; the "run 47908110266" it cites is the earlier code commit, and the head run is 47908592354 (also green).
- Minor, not blocking: `list` compares names with `<` (code-point order), fine for ASCII names.
