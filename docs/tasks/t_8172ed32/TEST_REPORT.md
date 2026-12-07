# T10 tester report (card t_8172ed32, PR #10)

Method: sandbox has no Swift; verified from exact-head CI logs (macos-15, job `ci`).
The developer's run 47920011835 on 3dbde17 was cancelled (runner not acquired, GitHub capacity) and could not be rerun with the bot token.
This report commit (2827e91, docs only) triggered run 47923631498: `ci` pass (1m53s). Steps Lint (swift format --strict), Core purity, Build (warnings as errors) and Test all green.
Code at 2827e91 is identical to developer commit 3dbde17 (diff is only this file).

## Results
- Full suite in CI (PR merge ref, includes T5-T7 already on main): Executed 166 tests, 0 failures, 0 skipped. (The handoff's "139" counts the branch without the later-merged T5-T7 work; the handoff says 139, CI shows 166 because the merge ref has more tests. Not a defect.)
- All 41 new tests passed: CLIFrameworkTests, ListShowCommandTests, DeleteDoctorCommandTests, LayoutFormatterTests (41 distinct passed test cases counted in the log).
- Delete removal-failure test (testDeleteRemovalFailureIsAnIOErrorExitOneNotThree) ran and passed on macOS (not skipped).

## Cases (pass) by AC
1 help/version: CLIFrameworkTests (help, per-subcommand help, version) pass.
2 usage errors exit 1: unknown subcommand/option/missing arg, invalid name pass.
3 show: missing (3), newer schema with `layout 'newer': ` prefix and "Upgrade macspace" (3), missing schemaVersion prefix, malformed, golden text pass.
4 list: empty/missing dir, golden table, mixed validity, not-JSON pass.
5 delete: exit 0, missing 3, twice 3, others untouched pass.
6 doctor: denied exit 2 with stdout instructions, granted exit 0 golden text, automation states pass.
7 stdout/stderr split: asserted in every CLI test.
Architect notes: testExitCodeErrorsKeepTheirCode (0-4), testStoreAndNameErrorsExitOne, delete I/O failure exit 1 pass.

## Uncovered criteria
None. Caveat (as documented in handoff): exit 4 is exercised only through CLIRunner.report since no command returns 4 until T11.

## Commands
gh run rerun 47920011835 (denied: token), git push origin HEAD:feat/t10-cli-framework, gh pr checks 10 --watch, gh run view 47923631498 --log.
No tester tests added; no application code changed.
