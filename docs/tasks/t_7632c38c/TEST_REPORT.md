# T11 TEST_REPORT (tester)

No Swift in the sandbox; verification is from exact-head CI logs. No tests added by the tester (handoff cases already automated by the developer).

Evidence: `gh run view 47943491858 --log` (macos-15, code head 093ee03): `Executed 257 tests, with 0 failures`; SaveCommandTests 11 passed, RestoreCommandTests 21 passed (32 total, 225 before). Lint (`swift format lint --strict`), core purity and warnings-as-errors steps ran in the same job. Head eb73f4b differs from 093ee03 only in docs/tasks/ (TEST_HANDOFF.md); its run 47943956643 is green (`ci` pass).

## Cases (all pass)
- AC1 save: WritesTheFileAndPrintsTheSummary, SavedFileDecodesAndMatchesTheFakeState, ExistingNameWithoutForce (exit 1), ForceOverwrites, InvalidNamesExitOne, SaveAppsWithoutWindowsAreKept, SaveHelpMentionsForce.
- Save failures: InvalidSnapshotIsAnErrorAndNothingIsWritten, InvalidSnapshotDoesNotTouchExistingLayoutOnForce, UnwritableStoreExitsOne (writeFailed -> 1).
- AC2 exit codes: 0 RestoreExitsZeroAndPrintsTheReport; 1 BadTimeoutsExitOneAndDoNothing / InvalidNameExitsOne; 2 MissingAccessibility (save and restore/dry-run); 3 MissingLayout, InvalidLayout, NewerSchema (`layout '<name>': ` prefix); 4 AnAppThatIsNotFound, AnUnmatchedWindow, TimeoutDefaultsToTwentySecondsAndExitsFour. Default timeout 20 verified.
- AC3: DryRunOutputEqualsPlanRenderAndARealRestoreFollowsThatPlan (dry-run == plan.render(); op-log == plan.actions), DryRunTargetFramesEqualTheFramesActuallySet.
- AC4 dry-run read-only: DryRunMakesNoWindowWriteAndNoLaunch, DryRunExitsZeroEvenWhenAppsAreNotFound.
- AC5: SaveThenRestoreAgainstTheSameState..., RestoreDoesNotTouchAppsThatAreNotInTheLayout.

## Uncovered criteria
None.

## Notes
- PR #12 still open at test time; a one-line array conflict on CLIFrameworkTests is possible when it lands (merge mergeable now).
- Handoff note: Linux "1 skipped" claim not verifiable here; macOS CI shows 257/0 failures.
- Only CommandSupport extension placed in SaveCommand.swift (acceptable, documented).
