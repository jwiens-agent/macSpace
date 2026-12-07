# T1 test report (tester)

PR #3, branch `feat/t1-skeleton-ci`. Developer head `e78c3ba`. The sandbox has no Swift, so results come from `macos-15` CI logs (Xcode 16.4, Swift 6.1.2).
The tester added no test files. The handoff cases are CI-log checks and the two AC3 throwaway commits.

## Cases
| # | Case | Result |
|---|---|---|
| 1 | Green run under 10 min on `e78c3ba` (run 47881982887, job `ci`, 33 s, cache hit) | PASS |
| 2 | Toolchain printed: macOS 15.8.2, `Xcode 16.4`, `Apple Swift version 6.1.2` | PASS |
| 3 | Lint step succeeded | PASS |
| 4 | `Purity check passed` | PASS |
| 5 | Build with warnings check: `Build complete!`, `No warnings in Sources or Tests` | PASS |
| 6 | `Executed 4 tests, with 0 failures` (3 RunnerSmokeTests, 1 SmokeTests) | PASS |
| 7 | Install smoke: `install -m 755 ...` then `0.1.0` | PASS |
| 8 | `ci.yml` checked against every bullet of PLAN section 7 (triggers, paths-ignore, concurrency, permissions, single job `ci`, macos-15, timeout 10, steps 1-8 in order, cache key and restore-keys) | PASS |
| 9 | Throwaway `import AppKit` as line 1 of `Sources/MacSpaceCore/Version.swift` (commit 543385d): run **47883355313** red at the purity step, log `Sources/MacSpaceCore/Version.swift:1:import AppKit`, later steps skipped | PASS |
| 10 | Throwaway `let unused = 1` in `CLIRunner.run` (commit b24da1b): run **47883525054** red at the build step, log `CLIRunner.swift:6:13: warning: initialization of immutable value 'unused' was never used` then `Compiler warnings in Sources or Tests`; lint and purity were green | PASS |
| 11 | `Package.swift`: macOS 14, only swift-argument-parser from 1.5.0, 5 targets plus 2 test targets with `Fixtures` resource; `Package.resolved` pins only swift-argument-parser 1.6.2 | PASS |
| 12 | RunnerSmokeTests: `--version` gives 0 and `0.1.0\n`; `--help` gives 0 with `USAGE: macspace`; `--bogus` gives 1 with stderr text and empty stdout (all 3 passed in CI) | PASS |
| 13 | Makefile targets and `PREFIX ?= $(HOME)/.local`, install builds only if the binary is missing | PASS |
| 14 | Diff scope: only PLAN T1 files plus `docs/tasks/t_aad303dd/` | PASS |

## Acceptance criteria coverage
AC1: cases 1-7. AC2: case 8. AC3: cases 9-10. AC4: cases 6 and 12. AC5: case 11. None uncovered.

## Commands
`gh run view <id> --log`, `gh run view <id> --json jobs`, `gh run list --branch feat/t1-skeleton-ci`.
Throwaway commits were pushed with `git push origin HEAD:feat/t1-skeleton-ci` and reverted with `git revert` (normal commits, no force push).
Red runs were pushed one at a time, because the concurrency group cancels the older run.

## Full suite
CI `Test` step: `Executed 4 tests, with 0 failures`. No tester tests added, so counts are unchanged.

## Handoff notes
Nothing wrong. Test case 6 matches the logs.
The final-head CI result is recorded in the Kanban verdict, since it exists only after this commit is pushed.
