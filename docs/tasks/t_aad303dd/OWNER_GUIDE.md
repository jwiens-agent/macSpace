# T1 owner guide: SwiftPM skeleton and CI

Kanban card: t_aad303dd

## What changed and why
This adds the empty shell of macSpace so every later task has somewhere to put code. It has the Swift package with its five targets,
a `macspace` command that only understands `--help` and `--version`, a `Makefile` for build and install, and a GitHub Actions job that
builds, lints and tests every pull request on a macOS runner. Because nobody on the team has a Mac, that job is how we know code compiles.
The job also refuses code that imports AppKit-family frameworks into the Core, CLI or test-support targets, and refuses compiler warnings in our own code.

## Run it on the Mac
```sh
git fetch origin && git checkout feat/t1-skeleton-ci
swift build
swift test
make install PREFIX=/tmp/macspace-try
/tmp/macspace-try/bin/macspace --version
```

## Manual checks
1. `swift test` → `Executed 4 tests, with 0 failures`.
2. `swift run macspace --version` → prints `0.1.0`, exit code 0 (`echo $?`).
3. `swift run macspace --help` → usage text starting with `USAGE: macspace`, exit 0.
4. `swift run macspace --bogus; echo $?` → an "Unknown option" message on stderr and exit code **1** (ArgumentParser alone would give 64).
5. `make install PREFIX=/tmp/macspace-try`, then `/tmp/macspace-try/bin/macspace --version` → `0.1.0`.
6. `make uninstall PREFIX=/tmp/macspace-try` → the file is gone. `make clean` removes `.build`.
7. On GitHub, open PR #3 → Checks → the `ci` job is green (first run took 1m25s).

## Files worth reading, in order
1. `Package.swift`: the targets and the one dependency (swift-argument-parser, macOS 14).
2. `.github/workflows/ci.yml`: the whole CI job, step by step.
3. `Sources/MacSpaceCLI/CLIRunner.swift`: maps ArgumentParser results to our exit codes (usage errors become 1).
4. `Sources/MacSpaceCLI/MacSpaceCommand.swift` and `CLIEnvironment.swift`: the root command and a placeholder environment that T10 will complete.
5. `Sources/macspace/main.swift`: the 15-line wiring.
6. `Tests/MacSpaceCLITests/RunnerSmokeTests.swift`: the exit-code tests.
7. `Makefile`, `README.md`, `.swift-format`, `.gitignore`, `Package.resolved`.

## Known limits
- Nothing was built locally; the sandbox has no Swift. The CI log is the evidence.
- `Package.resolved` pins swift-argument-parser 1.6.2, which satisfies `from: "1.5.0"`.
- The lint step uses the swift-format that ships with the runner's Xcode 16.4. Older Xcode versions on your Mac may format slightly differently.
- `MacSpaceSystem` and `MacSpaceTestSupport` contain only placeholder files until T13 and T3.
- The tester's throwaway commits for the purity and warning checks are not part of this change.
