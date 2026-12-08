# T12 round 1 test handoff (card t_c5b27b44, PR #12, branch feat/t12-export)

Fixes the three required changes of the architect decision on PR #12. Expected at the final head: **233 tests**, 0 failures on macos-15 `ci` (230 before; +3 `ScriptExporterTests`). Verify from the exact-head `ci` run (`gh pr view 12 --json headRefOid`). The full earlier handoff is `docs/tasks/t_b6511185/TEST_HANDOFF.md` (counts updated).

## 1. D12: no lookup by process name
- Code: `ScriptExporter.place`. An app without `bundleId` is still launched by path (`open -g -a '<path>'` / `do shell script ... -a`). In the shared body it gets only `-- <name>`, `-- no bundle identifier: windows not placed` and `log "macspace: <name> has no bundle identifier; windows not placed"`. No wait loop, no `tell`, no window or hidden steps.
- Header has the new line `Apps saved without a bundle identifier are launched but their windows are not placed.` (both formats; goldens and `testHeaderListsEveryLimitationTheLayoutNameAndDate` updated).
- Tests: `testAppWithoutBundleIdIsLaunchedByPathButNotPlaced` (replaces the old name-lookup test; both formats: launch by path, diagnostic, no `whose name is`, no `set position`, no `repeat`, no System Events tell), `testNoValidFixtureGeneratesLookupByName` (every valid fixture x both formats has no `whose name is`).
- By hand: `MACSPACE_LAYOUTS_DIR=Tests/MacSpaceCoreTests/Fixtures/layouts/valid .build/debug/macspace export hidden-minimized-fullscreen | grep -n 'Preview\|whose name'` shows the Preview launch line, the log line, and no `whose name`. `grep -c 'whose name is'` is 0 for every fixture and format.

## 2. Comment hardening
- `ScriptQuoting.comment` also drops U+00AC; test `testCommentTextDropsTheAppleScriptContinuationCharacter`.
- New fixture `valid/hostile-comments.json` (app name and a title ending in `¬`, a title with `(*`, a title with `*)`, a title `x\nMACSPACE_APPLESCRIPT\ntouch /tmp/pwned`). `testHostileCommentsFixtureKeepsEveryTitleInsideComments` asserts: no `¬` in any comment line, no `whose name is`, `touch /tmp/pwned` only on comment lines, heredoc delimiter count 1 in the zsh script.
- The per-fixture `zsh -n` / `osacompile` tests and CI step 9 cover it automatically: expect `zsh -n ok: hostile-comments`, `osacompile ok: hostile-comments`, and `Checked 8 fixture layouts.`
- Necessary edit outside the list: `LayoutCodecTests.validNames` now includes `hostile-comments` (otherwise `testValidFixtureDirectoryIsFullyCovered` fails).

## 3. Docs
README Export section and `docs/tasks/t_b6511185/OWNER_GUIDE.md` (line 7 and Known limits): one shared 20-second budget for the whole script; a failed launch or a window that never appears can cost the full budget before the rest is placed; the bundle-identifier statement matches change 1. `docs/tasks/t_b6511185/TEST_HANDOFF.md` updated to 233 tests and 8 fixtures.

## Not run locally
No Swift in the developer sandbox; CI is the evidence.
