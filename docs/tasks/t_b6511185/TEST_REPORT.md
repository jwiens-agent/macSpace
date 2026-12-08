# T12 test report (tester)

No Swift in the tester sandbox, so verification is from exact-head CI logs plus a hand review of the source. No tests were added: the developer's 18 `ScriptExporterTests` and 14 `ExportCommandTests` already cover every case in the handoff.

## CI evidence
- Code head d9e66c9: `ci` run 47930522460, success. `Executed 230 tests, with 0 failures`, no skips (osacompile tests ran, 1.4 s each).
- PR head 92e3ec2 (docs only on top of d9e66c9; `git diff --name-only d9e66c9 HEAD` lists only the two docs/tasks files): `ci` run 47932899377, success (32 s).
- Commands: `gh run view 47930522460 --log`, `gh pr checks 12 --watch`.

## Cases (all PASS in the CI log)
| # | AC | Result |
|---|----|--------|
| 1 | AC1 zsh -n for each valid fixture | PASS `testGeneratedZshPassesZshSyntaxCheckForEveryValidFixture` |
| 2 | AC1 osacompile | PASS `testGeneratedAppleScriptPassesOsacompileForEveryValidFixture`, `testZshHeredocBodyOfEveryFixtureCompilesAsAppleScript` |
| 3 | AC2 CI step 9 | PASS: log shows one `zsh -n ok` and one `osacompile ok` for each of 7 fixtures (hidden-minimized-fullscreen, hostile-strings, no-windows-app, single-display, two-displays, unknown-keys, untitled-and-duplicate-titles), then `Checked 7 fixture layouts.` |
| 4 | AC3 only System Events, `open -b` | PASS `testNoTellApplicationOtherThanSystemEvents`, `testLaunchUsesOpenWithBundleIdThenPath`, `testAppWithoutBundleIdIsLaunchedByPathAndFoundByName`. Source read: the only `tell application` is "System Events"; apps are found by bundle id |
| 5 | AC4 header | PASS `testHeaderListsEveryLimitationTheLayoutNameAndDate`; source lists six limitations plus name and date, in both formats |
| 6 | AC5 quoting | PASS `testShellQuoting`, `testAppleScriptQuoting`, `testCommentTextDropsControlCharactersAndLineBreaks`, `testHostileStringsNeverBreakOutOfTheirQuotesOrComments`. By hand: shell `'` becomes `'\''`; AppleScript escapes `\`, `"`, newline, CR, tab; `$` and backticks are literal inside quotes; comments drop control chars |
| 7 | AC6 golden | PASS `testGoldenZsh`, `testGoldenAppleScript` |
| 8 | AC7 CLI | PASS all 14 `ExportCommandTests` (default zsh 0, `--output` 0755 and "Wrote", applescript 0, bash 1 with no file, missing 3, newer schema 3 with layout-name prefix) |

## Full suite
230 tests, 0 failures on macos-15. Matches the handoff count (198 + 18 + 14).

## Scope
CI diff vs main: ci.yml has only step 9 added; no `[skip ci]` in any commit; T8 files untouched; README change is an Export section only. One edit outside the T12 file list (`CLIFrameworkTests.swift`, stub test drops `export`) is necessary and was disclosed.

## Uncovered criteria
None.

## Handoff notes
Handoff was accurate and followable. Minor: it says CI skips the docs-only head via paths-ignore, but a `ci` run did start on 92e3ec2 (it passed in 32 s).
