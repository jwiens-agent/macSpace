# T1 test handoff: SwiftPM skeleton and CI

Branch: `feat/t1-skeleton-ci`. PR: #3 (draft). Kanban card: t_aad303dd.
The sandbox has no Swift. Judge the task from the exact-head CI logs on `macos-15` (Xcode 16.4, Swift 6.1.2).
First green run on code head `ae006eb`: https://github.com/jwiens-agent/macSpace/actions/runs/47881515761 (1m25s).
Later commits only add docs under `docs/tasks/`. Confirm `ci` ran green on the final PR head sha as described below.

## Setup
```sh
cd /Users/jwiens/hermes-workspace/repos/macSpace/.worktrees/t_aad303dd
git fetch origin && git checkout feat/t1-skeleton-ci
HEAD_SHA=$(git rev-parse HEAD)
gh pr view 3 --json headRefOid        # must equal $HEAD_SHA
gh run list --branch feat/t1-skeleton-ci --json databaseId,headSha,conclusion,status,createdAt
gh run view <run-id> --log            # read the logs of the run whose headSha equals $HEAD_SHA
```

## Test cases

| # | What | How | Expected | AC |
|---|---|---|---|---|
| 1 | Green run, under 10 min | `gh run view <id>` for the head sha | `ci` is ✓, duration < 10m (first run 1m25s, cold cache) | AC1 |
| 2 | Toolchain printed | Log step "Print toolchain" | `sw_vers` lines, `Xcode 16.4`, `Apple Swift version 6.1.2` | AC1 |
| 3 | Lint ran | Log step "Lint" | Step succeeded, no diagnostics printed | AC1 |
| 4 | Purity ran | Log step "Core purity ..." | Prints `Purity check passed` | AC1 |
| 5 | Build with warnings check | Log step "Build (fail on warnings in our code)" | `swift build --build-tests` output, then `No warnings in Sources or Tests` | AC1 |
| 6 | Tests | Log step "Test" | `Executed 4 tests, with 0 failures` (3 in `RunnerSmokeTests`, 1 in `SmokeTests`) | AC1, AC4 |
| 7 | Install smoke | Log step "Install smoke" | `install -m 755 .build/release/macspace ".../inst/bin/macspace"` then a line `0.1.0` | AC1 |
| 8 | ci.yml vs PLAN section 7 | Read `.github/workflows/ci.yml` | `on:` only `pull_request` (with `paths-ignore` `**/*.md`, `docs/**`) and `workflow_dispatch`; `concurrency.group` is `ci-${{ github.event.pull_request.number \|\| github.ref }}` with `cancel-in-progress: true`; `permissions: contents: read`; one job `ci`; `runs-on: macos-15`; `timeout-minutes: 10`; steps in order: checkout@v4, toolchain print with hash output, cache@v4 (key = `runner.os` + `hashFiles('Package.resolved')` + toolchain hash, with restore-keys), lint, purity, build+warnings check, `swift test --skip-build`, install smoke | AC2 |
| 9 | Purity fails | Throwaway commit adding `import AppKit` as the first line of `Sources/MacSpaceCore/Version.swift`, push to PR branch | Run is red at "Core purity" step. Record run id. Revert with a normal commit | AC3 |
| 10 | Warning fails | Throwaway commit adding `let unused = 1` inside `CLIRunner.run` (Sources/MacSpaceCLI/CLIRunner.swift), push | Run is red at the build step (the line `... warning: initialization of immutable value 'unused' was never used` and `Compiler warnings in Sources or Tests`). Record run id. Revert with a normal commit | AC3 |
| 11 | Package manifest | Read `Package.swift` | `platforms: [.macOS(.v14)]`; the only `.package` is `swift-argument-parser` `from: "1.5.0"`; targets MacSpaceCore, MacSpaceSystem, MacSpaceCLI, MacSpaceTestSupport, executable macspace, tests MacSpaceCoreTests (resource `Fixtures`) and MacSpaceCLITests. `Package.resolved` pins swift-argument-parser 1.6.2 and nothing else | AC5 |
| 12 | Runner tests | Read `Tests/MacSpaceCLITests/RunnerSmokeTests.swift` | `--version` → 0, stdout `0.1.0\n`; `--help` → 0, stdout has `USAGE: macspace`; `--bogus` → **1**, stderr mentions `--bogus`, stdout empty | AC4 |
| 13 | Makefile | Read `Makefile` | targets build, test, install, uninstall, clean; `PREFIX ?= $(HOME)/.local`; install builds release only if the binary is missing, then `install -d` and `install -m 755` | PLAN T1 |
| 14 | Files stay in scope | `git diff --stat origin/main...HEAD` | Only the files on PLAN T1's Files line plus `docs/tasks/t_aad303dd/`; extra files are the two `Placeholder.swift` files, `CLIEnvironment.swift`, `MacSpaceCommand.swift`, `CLIRunner.swift`, `main.swift` and `Version.swift` (all listed in the T1 build text) | PLAN T1 |

## Edge cases and failure paths
- Cold cache: the first run has "Cache not found". A second run on the same lockfile and toolchain should print a cache hit or a restore-keys hit.
- Docs-only PR: a PR that changes only `*.md` or `docs/**` creates no `ci` run. This PR also changes code, so it does get runs.
- `CLIRunner.run(["--bogus"])` must never return 64.
- If the macOS job is cancelled with "runner not acquired" or no run is created, that is GitHub capacity. Block with kind `transient`.

## Full suite
```sh
swift test        # only on a Mac with Xcode; the CI "Test" step is the authority
```
Expected: `Executed 4 tests, with 0 failures`.
