# T13 tester report (PR #15)

**Live behaviour is UNVERIFIED.** This sandbox has no macOS, so displays, apps, Accessibility reads, permissions and the
frozen-app timing were not run. They are the owner's Checklist T13 in `docs/OWNER_GUIDE.md`. What follows is CI evidence
plus a code and document review.

## CI
- Reviewed head `ca48b17b9a4313ef634ff3060996d15cce644552`; `gh pr view 15` headRefOid is the same.
- `ci` run 47952018374 ran on exactly that sha: success. Log: `Purity check passed`, `No warnings in Sources or Tests`,
  `Executed 264 tests, with 0 failures (0 unexpected)`. Run 47951307585 (last code commit bffa7c9) also green.
- `git diff --name-only bffa7c9 HEAD`: README.md, docs/OWNER_GUIDE.md, docs/tasks/... only.
- Commands: `gh pr checks 15`, `gh run list --branch feat/t13-live-capture`, `gh run view 47952018374 --log | grep ...`.

## Code review against PLAN T13 (read only; commands: `git diff 8db05de HEAD`, reading each file)
| # | Item | Result |
|---|---|---|
| 1 | ScreenDisplayProvider: NSScreenNumber id, CGDisplayBounds frame, visibleFrame via `Rect.flippedFromCocoa(primaryHeight:)` with primary = origin (0,0), CFUUID string id, localizedName, backingScaleFactor, CGDisplayIsMain, `NSApplication.shared` only when screens empty | Pass |
| 2 | WorkspaceAppProvider: runningApplications mapped (regular policy, name, bundle id, path, hidden); locateApp by bundle id then path existence; launch/setHidden/activate throw `.notImplemented` | Pass |
| 3 | AXWindowSystem: `AXUIElementSetMessagingTimeout(app, 1.0)`, kAXWindowsAttribute, title/position/size/standard subrole/minimized/"AXFullScreen", ref registry, `frame(of:)`, CGWindowList with `.optionOnScreenOnly,.excludeDesktopElements`, layer 0, pid and bounds only; apiDisabled -> permissionDenied, invalidUIElement -> windowGone/appNotRunning; 5 write methods `.notImplemented`; no private API | Pass |
| 4 | LivePermissionChecker: prompt option false (no prompt); AEDeterminePermissionToAutomateTarget askUser false; 0/-1743/-1744/else mapping | Pass |
| 5 | RunLoopClock spins the run loop; monotonic uptime | Pass |
| 6 | LiveServices wires five services; main.swift uses it | Pass |
| 7 | Core, CLI, TestSupport unchanged (empty diffstat); no T12 files touched; Package.swift only adds the MacSpaceSystemTests target | Pass |
| 8 | Write methods throw `.notImplemented` (code, and 4 CI-run unit tests) | Pass |

## Checklist T13 vs AC2
Every AC2 item has numbered, concrete steps with expected results and a table row: doctor without permission (2-4, exit 2),
with permission (5-7, exit 0, Screen Recording not required), save with >=3 apps over 2 monitors (8-10), file at path (11),
show displays/names/frames, window-display, titles without Screen Recording, minimized/hidden/full-screen flags, z-order
(12-13), save again without --force exit 1 (14), list (15), restore --dry-run (16-17), plus the frozen-app timing (18-21).
I spot-checked the quoted output strings against source (`NOT granted`, `Screen Recording: not required`, `Saved layout`,
`use --force`, `CAPTURED`, `[minimized]`, `[hidden]`, `[full screen]`, `(no windows)`, `same display`, `matched by`): all exist.
Uncovered criteria: none in the code or document. AC3 (owner runs the checklist and records it on the PR) is pending by design.

## Notes (non-blocking)
- ScreenDisplayProvider drops a screen with no NSScreenNumber or no UUID (compactMap). If it is the only/main display, save
  fails validation and reports `cannot save`; a secondary display could be omitted without an error. It is documented in
  the handoff; the owner should confirm two displays in step 12.
- Windows with unreadable position/size are skipped (documented).
- The statement "a docs-only push does not run CI" was true for the earlier docs commits, but run 47952018374 did run on
  the docs head; harmless.
- Handoff was clear; no wrong statements found.

## Verdict
PASS on what can be tested here. Live capture is for the owner's Checklist T13 before merge.
