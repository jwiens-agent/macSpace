# T12 test handoff: Export (zsh and AppleScript)

Branch `feat/t12-export` (worktree branch `wt/t_b6511185`), PR #12. Card t_b6511185.

Expected counts at the final head: **233 tests** in the full suite (198 before T12 + 21 `ScriptExporterTests` + 14 `ExportCommandTests`; one existing stub test lost its `export` row but kept its name). On macOS CI all 233 run with 0 skipped. In a Linux sandbox 3 skip: the two osacompile tests plus one existing root-only delete test.

## Setup

CI is authoritative: read the `ci` run on the exact PR head SHA (`gh pr view 12 --json headRefOid`).
Local (macOS with Xcode 16+):

```sh
git fetch origin && git checkout feat/t12-export
swift build --build-tests
swift test                              # expect: Executed 233 tests, with 0 failures
swift format lint --strict --recursive Package.swift Sources Tests
make install PREFIX=/tmp/inst
scripts/check-export.sh /tmp/inst/bin/macspace
```

Linux (no osacompile; needs `zsh` installed): `swift test` gives 233 tests, 3 skipped, 0 failures. `scripts/check-export.sh` needs `osacompile`, so run only its zsh half there.

## Test cases

| # | AC | What | Input / command | Expected |
|---|---|---|---|---|
| 1 | 1 | zsh syntax of every valid fixture | `ScriptExporterTests.testGeneratedZshPassesZshSyntaxCheckForEveryValidFixture` | passes; each of the 8 fixtures (incl. `hostile-strings`, `hostile-comments`) accepted by `/bin/zsh -n` |
| 2 | 1 | AppleScript compiles | `testGeneratedAppleScriptPassesOsacompileForEveryValidFixture`, `testZshHeredocBodyOfEveryFixtureCompilesAsAppleScript` | pass on macOS (skip only when `/usr/bin/osacompile` is missing) |
| 3 | 2 | CI step 9 | `ci` log, step "Export check (zsh -n and osacompile for every valid fixture)" | for each of the 8 fixtures, one `zsh -n ok: <name>` and one `osacompile ok: <name>` line, then `Checked 8 fixture layouts.`; `hostile-strings` is included |
| 4 | 3 | Only System Events is targeted; `open -b` | `testNoTellApplicationOtherThanSystemEvents`, `testLaunchUsesOpenWithBundleIdThenPath`, `testAppWithoutBundleIdIsLaunchedByPathButNotPlaced` | pass. By hand: `MACSPACE_LAYOUTS_DIR=Tests/MacSpaceCoreTests/Fixtures/layouts/valid .build/debug/macspace export two-displays \| grep 'tell application'` prints only `tell application "System Events"` lines; `grep 'open -g -b'` shows the bundle ids |
| 5 | 4 | Header | `testHeaderListsEveryLimitationTheLayoutNameAndDate`, `testZshStartsWithShebangAndAppleScriptDoesNot` | pass: layout name, `Captured: 2023-11-14T22:13:20Z`, the limitations of PLAN 4.6 plus the bundle-identifier line, in both formats |
| 6 | 5 | Quoting | `testShellQuoting`, `testAppleScriptQuoting`, `testCommentTextDropsControlCharactersAndLineBreaks`, `testHostileStringsNeverBreakOutOfTheirQuotesOrComments` | pass. `'` becomes `'\''`; AppleScript escapes `\` and `"`, writes newline, CR, tab as `\n`, `\r`, `\t`; `$`, backtick stay literal inside quotes; control characters are removed from comments |
| 7 | 6 | Golden | `testGoldenZsh`, `testGoldenAppleScript` | pass (layout: Safari 2 windows, second minimized with a quoted title; Notes hidden, id only). Read the two literals in `ScriptExporterTests.swift` and check them against PLAN 4.6 |
| 8 | 7 | CLI | `ExportCommandTests` | default zsh to stdout 0; `--output` writes the file, mode 0755, prints `Wrote <path>`, exit 0; `--format applescript` 0; `--format bash` 1 with no file written; missing 3; newer schema 3 with `layout 'newer': ... Upgrade macspace.` |

## Edge cases and failure paths

- `export a/b` exits 1; `export work --output <dir>/no-such-dir/out.zsh` exits 1 with `cannot write`.
- `--format bash` exits 1 even when the layout does not exist (checked first).
- An existing output file is replaced and made 0755. AppleScript output files are not made executable.
- Export works with Accessibility denied (no permission check).
- By hand, quoting: `MACSPACE_LAYOUTS_DIR=Tests/MacSpaceCoreTests/Fixtures/layouts/valid .build/debug/macspace export hostile-strings` shows the path `'/Applications/It'\''s "odd" $dir/App.app'`, and the title with `$(rm -rf /)` only inside `#` and `--` comments.
- Scope: only T12 files changed, plus one line in `Tests/MacSpaceCLITests/CLIFrameworkTests.swift` (the "not implemented yet" stub test no longer lists `export`; it would otherwise fail).
- ci.yml: only step 9 added. No `[skip ci]` in any commit.

## Full suite

```sh
swift test      # Executed 233 tests, with 0 failures (macOS)
```
