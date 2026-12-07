# T2 tester report (card t_36a082ef)

Verdict: PASS. Evidence: exact-head CI log of run 47905602189 (macos-15 `ci`, head 1b8b9d3). No Swift in the tester sandbox, so no tests were added or run locally. I read the fixtures and tests against each AC.

| AC | Result | Evidence |
|---|---|---|
| 1 round trip, byte-stable, fractional, hostile | PASS | testEveryValidFixtureDecodes, testRoundTripIsEqualAndByteStable, testFractionalFramesSurviveRoundTrip, testHostileStringsSurviveRoundTrip, testValidFixtureDirectoryIsFullyCovered passed |
| 2 invalid fixtures map to specific case; newer-schema message | PASS | testInvalidFixturesThrowSpecificCases (table of all 11), testNewerSchemaMessage, testInvalidFixtureDirectoryIsFullyCovered passed |
| 3 unknown keys at every level | PASS | testUnknownKeysAtEveryLevelAreIgnored, testFixtureReallyHasUnknownKeysAtEveryLevel passed |
| 4 sorted keys, camelCase, ISO 8601 no fractions | PASS | testEncodedKeysAreSortedAndCamelCase, testCapturedAtIsISO8601WholeSecondsUTC, testCapturedAtKnownValue passed |
| 5 geometry incl. negative y and non-intersecting | PASS | GeometryTests 14/14 passed |

Full suite: 49 tests, 0 failures (Geometry 14, LayoutCodec 31, Smoke 1, RunnerSmoke 3). Lint and warnings-as-errors steps passed. Fixture set matches the PLAN list (7 valid including the extra unknown-keys.json, 11 invalid). Changed files are only on the T2 Files line plus docs/tasks.

Commands: `gh pr checks 4`, `gh run view 47905602189 --log`, `git diff --name-only 2536b89 HEAD`.

Uncovered criteria: none. Handoff notes: accurate; the extra fixture and the missing-key and schema 0 mappings are reasonable where PLAN is silent. This report is docs-only; CI evidence is carried over from run 47905602189.
