# T12 round 1 test report (tester)

Verified head: 334b583 (developer code 6eecc4a + tester tests 04c75b0 + merge of main). CI run 47949570984, job `ci`, macos-15: SUCCESS.
No Swift in the tester sandbox; all execution evidence is from that exact-head CI log (`gh run view 47949570984 --log`).

## Results
| Case | Result | Evidence |
|---|---|---|
| 1. Path-only app launched by path, diagnostic, no placement, both formats | PASS | `ScriptExporterTests.testAppWithoutBundleIdIsLaunchedByPathButNotPlaced` passed; limitation line present (ScriptExporter.swift:67, README 79 and 88) |
| 1b. No valid fixture generates `whose name is` (both formats) | PASS | `testNoValidFixtureGeneratesLookupByName` and tester `testHostileFixtureIsPresentAndEveryFixtureHasZeroLookupsByName` passed. grep of Sources and scripts finds no `whose name is`; the only hits are negative assertions in the two test files |
| 2. `ScriptQuoting.comment` strips U+00AC | PASS | `testCommentTextDropsTheAppleScriptContinuationCharacter` passed |
| 2b. hostile-comments fixture, delimiter count 1 | PASS | `testHostileCommentsFixtureKeepsEveryTitleInsideComments` and tester `testHostileFixtureHasOneHeredocDelimiterAndNoInjectedCommandLine` passed |
| 2c. CI step 9 on hostile fixture | PASS | `zsh -n ok: hostile-comments`, `osacompile ok: hostile-comments`, `Checked 8 fixture layouts.` |
| 3. Docs: shared 20 s budget, launch-failure wait, bundle-id statement | PASS | README line 79 reads as required; OWNER_GUIDE updated (diff read) |
| Tester: mixed path-only plus bundle-id app | PASS | `testPathOnlyAppAmongBundleIdAppsStillPlacesTheOthers` passed |

Full suite: 294 tests, 0 failures (includes T11 and T9 after the merge). Tester tests: `Tests/MacSpaceCoreTests/ScriptExporterTesterTests.swift` (3).

## Commands
`gh pr view 12 --json headRefOid,statusCheckRollup`; `gh run view 47949570984 --log`; grep of the log for test names and step-9 lines; `grep -rc 'whose name is' Tests Sources scripts`.

## Uncovered criteria
None.

## Handoff notes
The developer expected 233 tests (236 with tester tests); the real count is 294 because main (T11/T9) was merged in. Earlier runs 47939392852 and 47943218835 were cancelled for runner capacity; the Lint failure on 7a0dd43 was fixed in 04c75b0.
