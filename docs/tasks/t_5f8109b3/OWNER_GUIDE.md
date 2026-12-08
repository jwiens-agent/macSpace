# T13 owner guide: live capture and doctor

Kanban card: t_5f8109b3. Branch `feat/t13-live-capture`. This task needs your approval before merge: you run Checklist T13 on a
real Mac and record the result on the pull request.

## What changed and why
Until now macspace only ran against fakes, so on a real Mac `save` always said "Accessibility is missing". T13 adds the
real macOS layer, the read half: it asks macOS for your displays, your running apps and their windows (title, position,
size, minimized, full screen) and the front-to-back order, and it checks the Accessibility permission without ever
popping up a dialog. `save`, `show`, `list`, `restore --dry-run` and `doctor` now work on a real Mac. Actually moving
windows (`restore` for real) is still T14.

Titles come from Accessibility and the stacking order from window positions, so Screen Recording is never needed.
If macOS reports something that would not make a valid layout (no display, an app with no id and no path), `save`
prints `cannot save: ...`, exits 1 and writes nothing. It never invents data and never drops an app to make it pass.

## Run it on the Mac
```sh
git fetch origin && git checkout feat/t13-live-capture
make install
macspace doctor
```
Then follow **Checklist T13 (capture)** in `docs/OWNER_GUIDE.md`. It has 23 numbered steps, expected results, and a table for pass/fail.
It needs 2 monitors and takes about 15 minutes. Please post the filled table as a comment on the pull request.

## Quick manual checks (details are in the checklist)
1. `macspace doctor` without Accessibility for Terminal: exit 2 with instructions. With it: exit 0, "Screen Recording: not required".
2. `macspace save t13-test`: prints apps, windows, 2 displays and the path.
3. `macspace show t13-test`: both monitors with real names and positions; each window on the right monitor; titles present; `[minimized]`, `[hidden]`, `[full screen]` where they apply; your Terminal window is number 0.
4. `macspace save t13-test` again: exit 1 ("use --force"). `macspace list`: shows it.
5. `macspace restore t13-test --dry-run`: a plan, nothing moves.
6. Frozen-app timing (steps 18-21): `kill -STOP` TextEdit, then `time macspace save ...`; note the seconds.

## Files worth reading, in order
1. `docs/OWNER_GUIDE.md` (new): install, permissions, the checklist.
2. `Sources/MacSpaceSystem/ScreenDisplayProvider.swift`: displays; flips the macOS bottom-left coordinates to the top-left ones used everywhere.
3. `Sources/MacSpaceSystem/WorkspaceAppProvider.swift`: running apps. Launch/hide/activate are placeholders for T14.
4. `Sources/MacSpaceSystem/AXWindowSystem.swift`: windows through Accessibility; stacking order; error mapping. Write methods are T14.
5. `Sources/MacSpaceSystem/LivePermissionChecker.swift`: permission checks that never prompt.
6. `Sources/MacSpaceSystem/RunLoopClock.swift`, `LiveServices.swift`, `Sources/macspace/main.swift`: waiting and wiring.
7. `Tests/MacSpaceSystemTests/LiveSystemTests.swift` and the `Package.swift` test target for it.
8. `README.md`: new Permissions section.

## Known limits, and what was not tested
- **Not tested on a real Mac by the team.** The code compiles and the 301 tests pass (merged head db9621b) on the macOS CI runner, but no one has
  run the live reads. That is your checklist. If a macOS API behaves differently than expected, the checklist is where it shows.
- A window whose position or size macOS will not report is skipped (nothing is made up for it).
- Full-screen windows live on their own Space and may be missing from a capture unless that Space is active.
- Windows on other Spaces are usually not listed.
- An unresponsive app can slow `save`: each request to it waits up to 1 second. The checklist measures this once.
- Display and app names that macOS does not report fall back to empty or the bundle id; this is shown as is.
- `Package.swift` was changed only to add a test target; no new dependency.
- The README "Status" line near the top still describes the older state; it is left for the T12 merge to avoid a conflict.
