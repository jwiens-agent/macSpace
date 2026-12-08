# PLAN: macSpace v1

Status: proposed by the architect, for owner approval.
Source of truth for requirements: [SPEC.md](../SPEC.md) (main, commit 2d9250e). This plan says how it gets built.
Where this plan and SPEC.md disagree, SPEC.md wins and the conflict is a defect in this plan.

Two phases:
- **Phase 1 (T1–T15)** is the core: save, restore, list, show, delete, export, doctor. It covers SPEC Goals 1–4 and acceptance criteria 1–10.
- **Phase 2 (C1–C5, section 12)** is the optional window-contents add-on (SPEC Goal 5). It is outlined only. It is detailed and dispatched after the owner answers Q1 (which apps).

---

## 1. Architecture

```
                    macspace (executable target, ~20 lines: wiring only)
                                     │
          ┌──────────────────────────┴──────────────────────────┐
          ▼                                                     ▼
 MacSpaceCLI (library)                                MacSpaceSystem (library)
 ArgumentParser commands, CLIRunner,                  Thin live adapters, no logic:
 exit-code mapping, text output.                      AXWindowSystem (Accessibility),
 Talks only to MacSpaceCore types                     WorkspaceAppProvider (NSWorkspace),
 and protocols.                                       ScreenDisplayProvider (NSScreen/CG),
          │                                           LivePermissionChecker, RunLoopClock
          ▼                                                     │ implements
 MacSpaceCore (library, Foundation only) ◄──────────────────────┘ protocols
   Model + Geometry      LayoutCodec (JSON, schema + semantic validation)
   LayoutName/Store      SystemProtocols (DisplayProviding, WorkspaceProviding,
   LayoutAssembler           WindowSystem, PermissionChecking, Clock)
   DisplayMapper         WindowMatcher      RestorePlanner → RestorePlan
   RestoreExecutor (drives the protocols)   ScriptExporter (zsh, AppleScript)
   Formatters (show, list, plan, report)

 MacSpaceTestSupport (library, test-only): fakes for every protocol + layout builders
 Tests: MacSpaceCoreTests, MacSpaceCLITests (both use MacSpaceTestSupport; no permissions needed)
```

### Components

| Target | Kind | Owns | May import |
|---|---|---|---|
| `MacSpaceCore` | library | All logic: model, JSON, validation, names, storage, capture assembly, display mapping, matching, restore planning and execution (against protocols), script generation, text formatting. | `Foundation` only |
| `MacSpaceSystem` | library | One live implementation per protocol. Each method is a direct translation to one or a few system calls. No decisions, no loops except "read all windows". | `Foundation`, `AppKit`, `ApplicationServices`, `CoreGraphics` |
| `MacSpaceCLI` | library | `ParsableCommand`s, argument validation, `CLIRunner` (exit codes), wiring commands to Core. | `Foundation`, `ArgumentParser`, `MacSpaceCore` |
| `macspace` | executable | `main.swift`: build live `SystemServices`, call `CLIRunner.run`, `exit(code)`. | all of the above |
| `MacSpaceTestSupport` | library, used only by test targets | Fakes and builders. | `Foundation`, `MacSpaceCore` |

`MacSpaceCLI` does not depend on `MacSpaceSystem`. So every command is testable with fakes, and a CI grep check (T1) keeps AppKit/ApplicationServices/CoreGraphics out of Core and CLI.

### Data flow

**save:** `CLIRunner` → `SaveCommand` → permission check → `CaptureService.capture()` reads `DisplayProviding.currentDisplays()`, `WorkspaceProviding.runningApps()`, `WindowSystem.windows(of:)` per app and `WindowSystem.frontToBackFrames()` → the pure `LayoutAssembler.assemble(...)` builds a `Layout` → `LayoutStore.save` writes JSON atomically.

**restore:** load + validate → `RestorePlanner.plan(layout, displays, running apps, live windows, locate)` (pure) → with `--dry-run`, print `plan.render()` and stop → otherwise `RestoreExecutor` launches the apps the plan marks `launch`, polls (bounded by `--timeout`) until their windows appear, re-plans with the same pure function (only the window matches can change, never the target frames), then executes `plan.actions` in order through `WindowSystem` → prints a `RestoreReport` → exit 0 or 4.

**export:** load + validate → `ScriptExporter.generate(layout, format)` (pure) → stdout or `--output` file.

### Key decisions (one-line reasons)

| # | Decision | Reason |
|---|---|---|
| D1 | SwiftPM, `swift-tools-version:5.9`, Swift 5 language mode, `platforms: [.macOS(.v14)]`. | Builds with Xcode 15+ and Xcode 16/26 alike. Avoids Swift 6 strict-concurrency churn in AX/AppKit code that no one can compile locally. |
| D2 | Only dependency: `swift-argument-parser` (`from: "1.5.0"`), `Package.resolved` committed. | Approved in SPEC. It gives `--help`, `--version` and subcommands. The resolved file pins builds. |
| D3 | Everything synchronous (`ParsableCommand`, not `AsyncParsableCommand`). Waiting is done through `Clock.sleep`. | Simpler control flow. AX calls are synchronous anyway, and async wrappers would add no value. |
| D4 | Live `Clock.sleep` spins the main run loop (`RunLoop.current.run(until:)`), not `Thread.sleep`. | `NSWorkspace.runningApplications` and `NSRunningApplication` properties only update when the run loop runs. A CLI that sleeps would never see launched apps. |
| D5 | One coordinate space everywhere: global points, origin at the top-left of the primary (menu-bar) display, y pointing down. Same as Accessibility and `CGDisplayBounds`. | AX reads and writes in this space, so no conversion is needed on the hot path. `NSScreen` rects are flipped once in `ScreenDisplayProvider` using the pure `Rect.flippedFromCocoa(primaryHeight:)` from Core. |
| D6 | Core defines its own `Rect { x, y, width, height: Double }` instead of `CGRect`. | Explicit JSON (`CGRect` encodes as nested arrays), and Core stays free of CoreGraphics. |
| D7 | Window titles come from Accessibility (`kAXTitleAttribute`). Z-order comes from `CGWindowListCopyWindowInfo` (only pid and bounds are read). | Neither needs Screen Recording permission (only `kCGWindowName` does), so `doctor` reports Screen Recording as "not required". |
| D8 | No private APIs (no `_AXUIElementGetWindow`, no CGS/SkyLight). AX windows are paired with CG z-order entries by (pid, frame within 1 pt). | Public APIs keep working across macOS updates. Z-order is best effort in the SPEC anyway. |
| D9 | `MacSpaceCLI` is a library with `CLIRunner.run(args, env) -> Int32` and does not use `ParsableCommand.main()`. | ArgumentParser exits with 64 on usage errors, but the SPEC requires 1. It also makes every command, output and exit code testable in-process with fakes (SPEC AC8). |
| D10 | `MACSPACE_LAYOUTS_DIR` environment variable overrides the layouts directory. | Tests and the CI export check use fixture directories. Documented in the README as a testing aid. |
| D11 | Restore is "plan, then execute the plan". `RestorePlan.actions` is the one ordered list of actions. Dry-run renders it, and the executor performs exactly it. | SPEC AC6 becomes a direct test: the fake's recorded operations must equal the planned actions. |
| D12 | Exported scripts address apps only by bundle identifier at run time: `open -b <id>` to launch, and System Events `first process whose bundle identifier is "<id>"` to place windows. They never use `tell application "<App>"`. | `osacompile` resolves `tell application` targets at compile time and fails for apps that are not installed (such as CI runners). Bundle ids are also not localized. |
| D13 | The zsh export launches apps with `open`, then runs the shared AppleScript body through `osascript` with a quoted heredoc. The AppleScript export is the same body plus the launch step (`do shell script "open -b …"`). | One generator, two wrappers. Both use only `zsh`, `open` and `osascript` (SPEC Export). |
| D14 | Content adapters (Phase 2) add an optional `contents` field to window entries without a schema version bump. Unknown JSON keys are ignored by the decoder. | The change is additive. Layouts saved with `--contents` still restore on older v1 binaries, which just skip contents. |
| D15 | Install: `make install` copies the release binary to `$(PREFIX)/bin`, with `PREFIX ?= $(HOME)/.local`. `make uninstall` removes it. | Answers SPEC open question 2: no sudo, so no root-owned `.build`. `PREFIX=/usr/local` also works. Accessibility permission belongs to the terminal app, so the binary's location does not matter to TCC. |

---

## 2. Layout file format (schema version 1)

Path: `~/Library/Application Support/macSpace/layouts/<name>.json` (or `$MACSPACE_LAYOUTS_DIR/<name>.json`). The format is UTF-8, pretty-printed, with sorted keys (`JSONEncoder` `.prettyPrinted, .sortedKeys`) so files diff cleanly. Dates are ISO 8601 UTC in whole seconds. Key names are camelCase, the Swift `Codable` default.

```json
{
  "apps": [
    {
      "bundleId": "com.apple.Safari",
      "bundlePath": "/Applications/Safari.app",
      "hidden": false,
      "name": "Safari",
      "windows": [
        {
          "displayId": "9A1F0C2E-…",
          "frame": { "height": 1400, "width": 1280, "x": 1512, "y": -200 },
          "fullScreen": false,
          "minimized": false,
          "order": 0,
          "relativeFrame": { "height": 1400, "width": 1280, "x": 0, "y": 0 },
          "title": "Apple"
        }
      ]
    }
  ],
  "capturedAt": "2026-12-07T16:15:02Z",
  "displays": [
    { "frame": { "height": 982, "width": 1512, "x": 0, "y": 0 }, "id": "37D8…", "isMain": true,
      "name": "Built-in Retina Display", "scale": 2, "visibleFrame": { "height": 945, "width": 1512, "x": 0, "y": 37 } },
    { "frame": { "height": 1440, "width": 2560, "x": 1512, "y": -200 }, "id": "9A1F0C2E-…", "isMain": false,
      "name": "DELL U2720Q", "scale": 2, "visibleFrame": { "height": 1440, "width": 2560, "x": 1512, "y": -200 } }
  ],
  "macspaceVersion": "0.1.0",
  "schemaVersion": 1
}
```

Field meanings:
- `displays[].id` is the display UUID string (`CGDisplayCreateUUIDFromDisplayID`). `frame` and `visibleFrame` are in global top-left coordinates (D5). `visibleFrame` excludes the menu bar and Dock. `scale` is the backing scale factor.
- `apps[]` are regular-activation-policy apps, in workspace order. Apps with no standard windows are included, so that restore relaunches them.
- `windows[].frame` is the absolute frame and is authoritative. `relativeFrame` is `frame` offset by the display's `frame` origin; it is stored for the SPEC and for humans, and restore ignores it. `displayId` is the display with the largest intersection, falling back to the main display when there is no intersection. `order` is the global front-to-back index (0 = frontmost) across all windows in the layout.
- `contents` (Phase 2, optional, absent in Phase 1).

**Validation** (`LayoutCodec.decode`, every failure means exit 3 with a message that names the problem):
1. The file is valid JSON and has an integer `schemaVersion`. This is decoded first, on its own, so that a newer file gets a version message instead of a decoding error.
2. `schemaVersion == 1`. If it is greater: "layout '<name>' uses schema version N; this macspace supports version 1. Upgrade macspace." If it is smaller or 0: "unknown schema version N".
3. Full decode succeeds. Required keys must be present; unknown keys are ignored (D14).
4. Semantic rules: `displays` is non-empty; display ids are unique; exactly one display has `isMain`; every frame has `width > 0` and `height > 0`; `scale > 0`; every window `displayId` exists in `displays`; every app has a `bundleId` or a `bundlePath`; window `order` values are unique and ≥ 0.

**Names** (`LayoutName`): `^[A-Za-z0-9._-]{1,100}$`, not starting with `.`. ASCII only, so filenames stay portable. A leading dot would create a hidden file. An invalid name is a usage error (exit 1).

---

## 3. Interfaces (fixed by T2/T3; later tasks implement or consume them, and do not change them without an architect note)

```swift
// MacSpaceCore/Model/Geometry.swift (T2)
public struct Rect: Codable, Equatable, Hashable { public var x, y, width, height: Double }
extension Rect { var area: Double; func intersection(_:) -> Rect?; var center: (x: Double, y: Double)
                 func flippedFromCocoa(primaryHeight: Double) -> Rect   // y' = primaryHeight - (y + height)
                 func isClose(to: Rect, tolerance: Double) -> Bool }

// MacSpaceCore/Model/Layout.swift (T2)
public struct Layout: Codable, Equatable { schemaVersion: Int; macspaceVersion: String; capturedAt: Date;
                                           displays: [DisplayInfo]; apps: [AppEntry] }
public struct DisplayInfo: Codable, Equatable { id, name: String; isMain: Bool; frame, visibleFrame: Rect; scale: Double }
public struct AppEntry: Codable, Equatable { name: String; bundleId, bundlePath: String?; hidden: Bool; windows: [WindowEntry] }
public struct WindowEntry: Codable, Equatable { title: String; frame: Rect; displayId: String; relativeFrame: Rect;
                                                minimized, fullScreen: Bool; order: Int }
public enum MacSpaceVersion { public static let current = "0.1.0"; public static let schemaVersion = 1 }

// MacSpaceCore/System/SystemProtocols.swift (T3)
public struct WindowRef: Hashable { public let raw: Int }            // opaque handle issued by a WindowSystem
public struct LiveWindow: Equatable { ref: WindowRef; title: String; frame: Rect; isStandard, minimized, fullScreen: Bool }
public struct RunningApp: Equatable { pid: Int32; name: String; bundleId, bundlePath: String?; hidden, isRegular: Bool }
public struct AppLocation: Equatable { path: String }
public struct ZOrderEntry: Equatable { pid: Int32; frame: Rect }

public protocol DisplayProviding { func currentDisplays() -> [DisplayInfo] }
public protocol WorkspaceProviding {
    func runningApps() -> [RunningApp]
    func locateApp(bundleId: String?, bundlePath: String?) -> AppLocation?   // bundle id first, then path if it exists
    func launch(_ app: AppLocation) throws -> Int32                         // pid; does not activate
    func setHidden(pid: Int32, _ hidden: Bool) throws
    func activate(pid: Int32) throws
}
public protocol WindowSystem {
    func windows(of pid: Int32) throws -> [LiveWindow]                      // front-to-back for this app
    func frontToBackFrames() -> [ZOrderEntry]                               // on-screen, layer 0
    func frame(of window: WindowRef) throws -> Rect
    func setPosition(_ window: WindowRef, x: Double, y: Double) throws
    func setSize(_ window: WindowRef, width: Double, height: Double) throws
    func setMinimized(_ window: WindowRef, _ value: Bool) throws
    func setFullScreen(_ window: WindowRef, _ value: Bool) throws
    func raise(_ window: WindowRef) throws
}
public enum PermissionState: String { case granted, denied, notDetermined, unknown }
public protocol PermissionChecking {
    func accessibilityTrusted() -> Bool                                      // never prompts
    func automationState(targetBundleId: String) -> PermissionState          // never prompts
}
public protocol Clock { func now() -> Double /* monotonic seconds */; func sleep(_ seconds: Double) }
public enum SystemError: Error, Equatable { case permissionDenied, appNotRunning(Int32), windowGone(WindowRef),
                                            operationFailed(String), launchFailed(String), notImplemented(String) }
public struct SystemServices { displays: DisplayProviding; workspace: WorkspaceProviding; windows: WindowSystem;
                               permissions: PermissionChecking; clock: Clock
                               static let unavailable: SystemServices }  // placeholder used by main.swift until T13:
                                    // no displays/apps, accessibilityTrusted() == false, every other call throws .notImplemented

// MacSpaceCLI/CLIEnvironment.swift (T10)
public protocol TextOutput: AnyObject { func write(_ s: String) }
public struct CLIEnvironment { services: SystemServices; store: LayoutStore; stdout, stderr: TextOutput;
                               now: () -> Date; version: String }
public enum ExitStatus: Int32 { case success = 0, usage = 1, permission = 2, layout = 3, partial = 4 }
public enum CLIRunner { public static func run(_ arguments: [String], env: CLIEnvironment) -> Int32 }
```

Exit code rules (SPEC CLI, plus the decisions in Q3):
- `--help` and `--version` exit 0 and print to stdout.
- ArgumentParser parse and validation errors print to stderr and exit **1**. So do an invalid layout name, `save` onto an existing name without `--force`, a non-positive `--timeout`, and an unwritable `--output`.
- A missing Accessibility permission exits 2 (`save`, `restore` including `--dry-run`, `doctor`). It is checked before any other work.
- A layout that is not found, unreadable, malformed, of a newer or unknown schema, or semantically invalid exits 3.
- `restore` exits 4 when any app is not found, any saved window is unmatched, or any window operation failed after the retry. It exits 0 otherwise. A size changed by the app itself (a minimum or fixed size) is a warning and not a failure.

---

## 4. Algorithms (pure, in Core)

### 4.1 Capture assembly (`LayoutAssembler`, T7)
1. Keep apps with `isRegular`. Keep windows with `isStandard`, `width > 0` and `height > 0`.
2. Display = the display with the largest intersection area. Ties go to the earlier display in `currentDisplays()` order. No intersection means the main display. `relativeFrame = frame` minus the display's `frame` origin.
3. Order: walk `frontToBackFrames()`. Each entry claims the first not-yet-ordered window with the same pid whose frame is within 1 pt. Windows that are never claimed (minimized, other Space, off-screen) follow, in app order, then AX order. Renumber 0…n-1.
4. `capturedAt` is truncated to whole seconds, so JSON round-trips exactly.

### 4.2 Display mapping (`DisplayMapper`, T5)
- Target for a saved display: a connected display with the same `id`. Otherwise a connected display with the same `name`, preferring one with the same `frame` size and then the first in order. Otherwise the main display. The mapping records the reason (`sameId`, `sameName`, `mainFallback`).
- Frame: if the saved and target `visibleFrame` are equal, the frame is returned **unchanged**, with no clamp (a faithful restore, see Q5). Otherwise, with `s` = the saved display's visibleFrame and `t` = the target's:
  `x' = t.x + (x - s.x) * t.w / s.w`, `y' = t.y + (y - s.y) * t.h / s.h`, `w' = w * t.w / s.w`, `h' = h * t.h / s.h`, each rounded to the nearest point, and then **clamped**.
- Clamp to visible frame `v`: `w = min(w, v.w)`, `h = min(h, v.h)`, `x = min(max(x, v.x), v.x + v.w - w)`, and the same for y.
- The same rule covers "same display, resolution changed" and "same display, arrangement moved". The origin moves, so the frames are translated (and scaled when the size changed).

### 4.3 Window matching (`WindowMatcher`, T6), per app
- Saved windows are sorted by `order`. Live windows are filtered to `isStandard` and kept in AX (front-to-back) order.
- Pass 1 (title): for each saved window with a **non-empty** title, in order, take the first unused live window with an exactly equal title.
- Pass 2 (order): pair the remaining saved windows in order with the remaining live windows in order.
- Result: `pairs [(savedIndex, LiveWindow, by: .title|.order)]`, `unmatchedSaved [savedIndex]`, `extraLive [WindowRef]`. Extra windows are ignored and never touched.

### 4.4 Restore plan (`RestorePlanner`, T8)
`plan(layout:displays:running:liveWindows:[Int32: [LiveWindow]]:locate:) -> RestorePlan`:
- Display mappings for every saved display (4.2).
- Per app: `.running(pid)` (matched by bundle id, then bundle path; the first instance wins), `.launch(AppLocation)`, or `.notFound`. Per window: target display and target frame (4.2), the wanted minimized and full-screen state, and the match: `.live(ref, by)` / `.pendingLaunch` / `.unmatched`.
- `actions: [PlannedAction]`, in this order:
  1. `launch(app)` for each app to launch.
  2. `unhide(app)` for each running app that is hidden now and has matched windows.
  3. Per matched window, back-to-front by saved order: `exitFullScreen(w)` if live is full screen; `unminimize(w)` if live is minimized; `place(w, targetFrame)`.
  4. `minimize(w)` for windows saved minimized.
  5. `enterFullScreen(w)` for windows saved full screen.
  6. `raise(w)`, back-to-front, for matched windows that are neither minimized nor full screen.
  7. `hide(app)` for apps saved hidden; `unhide(app)` for apps saved visible that are hidden now (if step 2 has not already done it).
- `render() -> String`: a deterministic text listing of the display mappings, the apps (status), each window (saved title → match → target frame, flags) and the numbered action list. `--dry-run` prints exactly this.

### 4.5 Restore execution (`RestoreExecutor`, T9)
1. Plan with the current state. Execute the `launch` actions; a launch error turns that app into `notFound` in the report.
2. Wait: poll every 0.25 s with `clock.sleep`, until every launched app has at least as many standard windows as it has saved windows, or until `--timeout` seconds have passed since the start of the wait (one overall deadline).
3. Re-read the running apps and windows, then re-plan. Execute the remaining actions in order:
   - `place`: setPosition → setSize → setPosition. This handles moves between displays of different sizes. Then read back `frame(of:)`. If the origin is more than 2 pt off, retry once; still off means "not placed". A size difference only is a warning.
   - `exitFullScreen` / `enterFullScreen`: after the call, poll `windows(of:)` for up to 2 s until the state matches (the animation takes time).
   - Errors from any single operation are recorded against that window or app. The executor continues and never aborts. `SystemError.permissionDenied` is also listed under "permission problems".
4. `RestoreReport`: windows placed / total, unmatched windows (app + title), windows not placed (reason), apps not found, permission problems, size warnings. `exitCode` is 0 or 4. `render()` gives the summary text.

### 4.6 Script export (`ScriptExporter`, T12)
- Header comment: the generator, the macspace version, the layout name, the capture date, and **limitations**: no display remapping (absolute frames); windows matched by order per app, not title; needs Accessibility and Automation (System Events) permission for the app that runs it; uninstalled apps are skipped; Spaces are not handled; minimized, full-screen and hidden states and z-order are best effort.
- Per app, in layout order: launch with `open -g -b '<id>'`, falling back to `open -g -a '<path>'`, and report and skip if both fail.
- AppleScript body: `set deadline` to 20 s, then wait until each app's process exists and has at least as many windows as were saved (or the deadline passes). Then for window i (saved per-app order) of `first process whose bundle identifier is "<id>"`: set position, size, position, then `AXMinimized` / `AXFullScreen` via `set value of attribute`. Then `set visible of p to false` for hidden apps. Every per-window step is wrapped in `try … end try`.
- Quoting: shell strings are single-quoted (`'` → `'\''`). AppleScript strings escape `\` and `"`. The heredoc delimiter is quoted (`<<'MACSPACE_APPLESCRIPT'`). Comments carry titles with control characters and newlines removed.
- `zsh` output starts with `#!/bin/zsh`, and `--output` files are made executable (0755).

---

## 5. Repository layout

```
Package.swift  Package.resolved  Makefile  .swift-format  .gitignore  README.md  SPEC.md
.github/workflows/ci.yml
scripts/check-export.sh                       (T12)
docs/PLAN.md  docs/OWNER_GUIDE.md             (OWNER_GUIDE: T13, T14, T15)
Sources/
  macspace/main.swift                         (T1 stub; T13 wires live services)
  MacSpaceCore/
    Version.swift                             (T1)
    Model/Geometry.swift  Model/Layout.swift  (T2)
    Persistence/LayoutCodec.swift             (T2)
    Persistence/LayoutName.swift  Persistence/LayoutStore.swift   (T4)
    System/SystemProtocols.swift              (T3)
    Capture/LayoutAssembler.swift  Capture/CaptureService.swift   (T7)
    Restore/DisplayMapper.swift               (T5)
    Restore/WindowMatcher.swift               (T6)
    Restore/RestorePlan.swift  Restore/RestorePlanner.swift       (T8)
    Restore/RestoreExecutor.swift  Restore/RestoreReport.swift    (T9)
    Export/ScriptExporter.swift  Export/ScriptQuoting.swift       (T12)
    Present/LayoutFormatter.swift             (T10)
  MacSpaceSystem/
    ScreenDisplayProvider.swift  WorkspaceAppProvider.swift  AXWindowSystem.swift
    LivePermissionChecker.swift  RunLoopClock.swift  LiveServices.swift   (T13 creates; T14 fills write operations)
  MacSpaceCLI/
    MacSpaceCommand.swift  CLIRunner.swift  CLIEnvironment.swift  (T1 stub; T10)
    Commands/ListCommand.swift  ShowCommand.swift  DeleteCommand.swift  DoctorCommand.swift  (T10)
    Commands/SaveCommand.swift  RestoreCommand.swift  (T10 stubs; T11)
    Commands/ExportCommand.swift                       (T10 stub; T12)
  MacSpaceTestSupport/
    Fakes.swift  LayoutBuilder.swift          (T3; later tasks may add builders in new files only)
Tests/
  MacSpaceCoreTests/<Topic>Tests.swift        (one file per task topic)
  MacSpaceCoreTests/Fixtures/layouts/valid/*.json  invalid/*.json   (T2; T12 may add valid fixtures)
  MacSpaceCLITests/<Command>Tests.swift
```

Test framework: XCTest (in every Xcode version; `swift-testing` would need Xcode 16). Fixtures are SwiftPM test resources (`resources: [.copy("Fixtures")]`).

---

## 6. Building, testing, installing

```sh
swift build                    # debug build
swift test                     # needs Xcode (Command Line Tools alone may lack XCTest)
make build                     # swift build -c release
make install                   # → ~/.local/bin/macspace   (PREFIX=/usr/local make install, with sudo if needed)
make uninstall
MACSPACE_LAYOUTS_DIR=/tmp/l macspace list    # use another layouts directory
```

The team has no macOS. GitHub Actions is the only place code is compiled and tested. Developers push early and read the CI logs. Testers judge a task from the green `ci` run on the PR's head SHA, the test code and the diff. Live behaviour is checked only by the owner, on tasks marked **[OWNER APPROVAL BEFORE MERGE]**, with the checklist in `docs/OWNER_GUIDE.md`.

---

## 7. CI rules

`.github/workflows/ci.yml` (T1; T12 adds the export step). Acceptance criteria:
- Triggers: `pull_request` and `workflow_dispatch` only. No `push` and no `schedule`.
- `paths-ignore: ['**/*.md', 'docs/**']` on `pull_request`, so docs-only PRs such as this plan skip CI.
- `concurrency: { group: "ci-${{ github.event.pull_request.number || github.ref }}", cancel-in-progress: true }`.
- `permissions: contents: read`.
- Exactly one job, named `ci`, with `timeout-minutes: 10`. No matrix and no separate gate job.
- **`runs-on: macos-15`**. This is a deliberate deviation from the team default of `ubuntu-latest`. SPEC AC1 and AC7 require macOS runners (`swift build`/`swift test` with AppKit/ApplicationServices, and `osacompile`). The label is pinned instead of `macos-latest` so the Xcode/Swift version does not change underneath us. Cost: the repo is public, so standard macOS runners cost nothing. If the repo ever became private, an estimated 3–5 min per run would bill at 10x (30–50 minutes per run). Per the owner's instruction on the planning card, this does **not** make T1 an owner-approval task; merging this plan approves it.
- Steps, in order:
  1. `actions/checkout@v4`
  2. Print toolchain: `sw_vers; xcodebuild -version; swift --version`, and write a hash of `swift --version` to a step output.
  3. `actions/cache@v4` for `.build`, keyed on `runner.os`, `hashFiles('Package.resolved')` and the toolchain hash, with a `restore-keys` prefix.
  4. Lint: `swift format lint --strict --recursive Package.swift Sources Tests` (swift-format ships with the Xcode 16+ toolchain; no extra dependency). Config in `.swift-format`.
  5. Core purity: fail if `grep -rEn '^\s*import\s+(AppKit|Cocoa|ApplicationServices|CoreGraphics|Carbon)' Sources/MacSpaceCore Sources/MacSpaceCLI Sources/MacSpaceTestSupport` finds anything.
  6. Build with warnings check: `swift build --build-tests 2>&1 | tee build.log`, then fail if `grep -E "^$GITHUB_WORKSPACE/(Sources|Tests)/.*: warning:" build.log` matches. Warnings in our own code fail CI, and dependency warnings are ignored. `-warnings-as-errors` is not used because it clashes with SwiftPM's `-suppress-warnings` for remote packages.
  7. `swift test --skip-build`
  8. Install smoke: `make install PREFIX="$RUNNER_TEMP/inst"` then `"$RUNNER_TEMP/inst/bin/macspace" --version`.
  9. (from T12) `scripts/check-export.sh`: for every `Tests/MacSpaceCoreTests/Fixtures/layouts/valid/*.json`, run the built binary with `MACSPACE_LAYOUTS_DIR` pointing at that directory, `export --format zsh` → `zsh -n`, and `export --format applescript` → `osacompile -o "$RUNNER_TEMP/x.scpt"`.
- Tests must not need any permission, any real window or any network. Tests that run `/bin/zsh` or `/usr/bin/osacompile` through `Process` are allowed; these tools exist on every macOS runner.

---

## 8. Risks

- **No local build.** Every compile error is found in CI, which means slow iteration and a temptation to make large PRs. Mitigations: small tasks; interfaces fixed up front (section 3); a warm cache. Developers should push a first compiling commit early.
- **Accessibility quirks.** Some apps (Electron, Java, Qt) report non-standard subroles, have minimum or fixed sizes, animate moves, or ignore size changes. Mitigations: position/size/position, a read-back check, a retry, and size differences as warnings only. T14 also turns off `AXEnhancedUserInterface` on the app element during placement and restores it afterwards (a known cause of failed or animated moves, for example in Chrome and Electron when assistive features are active).
- **Full-screen windows live on their own Space.** AX may not report them unless that Space is active, so they may be missing from a capture. Entering and leaving full screen is animated and asynchronous. Both are documented as best-effort limitations.
- **Other Spaces.** AX usually lists only the current Space's windows. Moving a window that is on another Space does not bring it to the current Space. This is documented as a limitation (SPEC already scopes Spaces out).
- **CLI process and AppKit.** `NSWorkspace` state only refreshes while the run loop spins (D4). `NSScreen.screens` in a non-app process can be empty on some systems; if T13 sees that, `ScreenDisplayProvider` touches `NSApplication.shared` first (the activation policy stays `.prohibited`, so no Dock icon appears).
- **Unresponsive apps** can block AX calls. T13 sets `AXUIElementSetMessagingTimeout(appElement, 1.0)`.
- **Display UUIDs** can change for some docks and adapters. The name fallback covers that, and then the main-display fallback.
- **Permission attribution.** Accessibility and Automation grants belong to the terminal app (Terminal, iTerm2, …), not to `macspace`. Running it from a new terminal app needs a new grant. `doctor` and the README say so.
- **`osacompile` on CI.** Compiling `tell application "System Events"` loads the System Events dictionary. This works on runners and needs no permission. D12 avoids compile-time resolution of user apps.
- **CI time on macOS.** A cold build with ArgumentParser takes roughly 2–4 min, well under the 10-minute cap. If cold runs pass 7 min, T1's developer flags it on the card.
- **Docs-only PRs skip CI.** If `ci` ever becomes a required check, Markdown-only PRs would wait forever. Keep it non-required.

## 9. Open questions for the owner

Each question has a default that this plan implements unless the owner says otherwise.

| # | Question | Default in this plan |
|---|---|---|
| Q1 | SPEC open question 1: which apps get content adapters? | Phase 2 proposes all four candidates as separate, droppable tasks, in this order: Finder (folder), Safari (tab URLs), Terminal (working directory), Google Chrome (tab URLs). Phase 2 is not dispatched until the owner confirms the list. |
| Q2 | SPEC open question 2: install method. | D15: `make install` to `~/.local/bin` (no sudo), with `PREFIX=/usr/local` as an option, plus `make uninstall`. The README shows how to add `~/.local/bin` to PATH. |
| Q3 | Exit codes the SPEC does not list: `save` onto an existing name without `--force`, an unwritable `--output`, and other I/O failures. | Exit 1, with a clear message on stderr. |
| Q4 | Should empty window titles take part in title matching? | No. Empty-title windows match by order only, because many apps have several untitled windows. |
| Q5 | Clamping when the display is unchanged (same visible frame). | No clamp: the frame is restored exactly, even if it was partly off-screen at capture. Clamping applies whenever the display or its geometry changed (SPEC Monitor changes). |
| Q6 | `restore --dry-run` exit code. | 0 when a plan was produced (still 2/3 for permission/layout errors). The plan text shows not-found apps and unmatched windows. |
| Q7 | Running regular apps with no windows at capture: include them? | Yes. They are captured with `windows: []` and launched on restore. |
| Q8 | Z-order restore activates apps one by one (brief flicker), and focus ends on the layout's frontmost app. | Accept as best effort (SPEC). |

---

## 10. Traceability (SPEC acceptance criteria → tasks)

| SPEC AC | Covered by |
|---|---|
| 1 build/test on macOS CI for every PR | T1 (and every later task's green `ci`) |
| 2 core separated behind interfaces, fakes, no permissions | T1 purity check, T3 protocols and fakes, T2–T12 unit tests |
| 3 JSON round trip; invalid/newer schema → exit 3 | T2 (codec), T4 (store), T10 (CLI exit 3) |
| 4 display mapping tests | T5 |
| 5 window matching tests | T6 |
| 6 dry-run = real plan | T8 (`actions`), T9 (executor executes `actions`), T11 (CLI test comparing both) |
| 7 export zsh -n / osacompile in CI | T12 |
| 8 commands, options, exit codes | T10, T11, T12 (CLI tests with fakes) |
| 9 owner manual check on a real Mac | T13, T14 (checklists), T15 (end-to-end checklist incl. unplugged monitor) |
| 10 README | T15 (sections added incrementally by T10–T14) |

---

## 11. Phase 1 task list

Legend: **[OWNER APPROVAL BEFORE MERGE]** marks tasks that need a live test on real Mac windows (owner rule). Only T13, T14 and T15 carry it. All other accepted tasks merge on green `ci` plus review.
"Files" lists the files a task may create or edit. A task that finds it needs another file, a new dependency, or an interface change from section 3 flags it on its card instead.
Every task: `ci` must be green on the PR head SHA. New logic comes with XCTest tests in the matching test file.

Parallel waves (no two tasks in a wave share a file):

| Wave | Tasks |
|---|---|
| 1 | T1 |
| 2 | T2 |
| 3 | T3 ∥ T4 ∥ T5 |
| 4 | T6 ∥ T7 ∥ T10 |
| 5 | T8 ∥ T12 |
| 6 | T9 |
| 7 | T11 |
| 8 | T13 |
| 9 | T14 |
| 10 | T15 |

---

### T1: SwiftPM skeleton and CI
- **Depends on:** none
- **Build:**
  - `Package.swift` per D1/D2 and section 1: targets `MacSpaceCore`, `MacSpaceSystem`, `MacSpaceCLI`, `MacSpaceTestSupport`, executable `macspace`, test targets `MacSpaceCoreTests` (with `Fixtures` resource, which may be an empty `.gitkeep` directory for now) and `MacSpaceCLITests`. Product: executable `macspace`. Commit `Package.resolved`.
  - `Sources/MacSpaceCore/Version.swift` (`MacSpaceVersion`, section 3). One placeholder file per other library target.
  - `MacSpaceCLI`: a minimal `MacSpaceCommand` root (`commandName: "macspace"`, `version: MacSpaceVersion.current`, no subcommands yet) and a minimal `CLIRunner.run(_:env:)` that implements the exit-code mapping for help, version and parse errors (section 3). `CLIEnvironment` may be a placeholder struct in T1; T10 completes it.
  - `Sources/macspace/main.swift`: calls `CLIRunner.run(Array(CommandLine.arguments.dropFirst()), …)` and exits with its code.
  - `Makefile`: `build`, `test`, `install`, `uninstall`, `clean` per D15 (`install` copies `.build/release/macspace` with `install -m 755`, creating `$(PREFIX)/bin`; `install` depends on `build` (always runs an incremental `swift build -c release` first, so it never installs a stale binary)).
  - `.swift-format` (4-space indent, line length 120), `.gitignore` (`.build/`, `.swiftpm/`, `*.xcodeproj`, `.DS_Store`).
  - `.github/workflows/ci.yml` per section 7, steps 1–8.
  - `README.md`: a short description, plus a Build and Install section (section 6 commands).
- **Files:** `Package.swift`, `Package.resolved`, `Makefile`, `.swift-format`, `.gitignore`, `.github/workflows/ci.yml`, `README.md`, `Sources/**` placeholders listed above, `Tests/MacSpaceCoreTests/SmokeTests.swift`, `Tests/MacSpaceCLITests/RunnerSmokeTests.swift`, `Tests/MacSpaceCoreTests/Fixtures/.gitkeep`.
- **Acceptance criteria:**
  1. The PR shows a green `ci` run on its head SHA, under 10 minutes. The log shows the toolchain versions, lint, the purity check, the build, the tests and the install smoke step.
  2. `ci.yml` meets every bullet of section 7 (tester checks each one: triggers, paths-ignore, concurrency, permissions, single job `ci`, `macos-15`, timeout 10, cache).
  3. A tester-made throwaway commit that adds `import AppKit` to a Core file makes the purity step fail, and one that adds an unused variable in `Sources/` makes the warnings step fail. Show the red runs in the test report, then revert.
  4. Tests: `CLIRunner.run(["--version"])` returns 0 and prints `0.1.0`; `["--help"]` returns 0; `["--bogus"]` returns **1** (not 64) and writes to stderr.
  5. `Package.swift` declares macOS 14 and only the `swift-argument-parser` dependency.
- **Tests required:** `SmokeTests` (a trivial Core test), `RunnerSmokeTests` (criterion 4).

### T2: Layout model, geometry and JSON codec
- **Depends on:** T1
- **Build:** `Rect` and helpers, the `Layout` model (section 3); `LayoutCodec.encode(_:) -> Data` and `LayoutCodec.decode(_ data: Data, name: String) throws -> Layout` (it throws only `LayoutError`; typed `throws(...)` is not used because it needs Swift 6) per section 2 (encoder options, two-stage version check, semantic validation). `LayoutError` cases: `notFound(String)`, `unreadable(String)`, `malformedJSON(String)`, `missingSchemaVersion`, `unsupportedSchemaVersion(found: Int, supported: Int)`, `invalid(String)`, each with a user-facing `message`. Fixtures under `Tests/MacSpaceCoreTests/Fixtures/layouts/`: `valid/` (`two-displays.json`, `single-display.json`, `hidden-minimized-fullscreen.json`, `untitled-and-duplicate-titles.json`, `hostile-strings.json` with quotes, backslashes, `$`, backticks, `'`, newlines and emoji in titles and names, `no-windows-app.json`) and `invalid/` (`newer-schema.json` (v2), `zero-schema.json`, `missing-schema.json`, `not-json.json`, `missing-displays-key.json`, `no-main-display.json`, `two-main-displays.json`, `dangling-display-id.json`, `zero-size-frame.json`, `duplicate-order.json`, `app-without-bundle.json`).
- **Files:** `Sources/MacSpaceCore/Model/Geometry.swift`, `Sources/MacSpaceCore/Model/Layout.swift`, `Sources/MacSpaceCore/Persistence/LayoutCodec.swift`, `Tests/MacSpaceCoreTests/GeometryTests.swift`, `Tests/MacSpaceCoreTests/LayoutCodecTests.swift`, `Tests/MacSpaceCoreTests/Fixtures/layouts/**`.
- **Acceptance criteria:**
  1. Every `valid/` fixture decodes. Re-encoding and decoding again gives an equal `Layout`, and encoding is byte-stable (encode(decode(encode(x))) == encode(x)), including fractional frame values and `hostile-strings.json`.
  2. Every `invalid/` fixture throws the specific `LayoutError` case (a test table maps fixture → case). `newer-schema.json` gives `unsupportedSchemaVersion(found: 2, supported: 1)`, and its message contains "Upgrade macspace".
  3. A JSON with an extra unknown key at every level decodes (D14).
  4. Encoded output has sorted keys, camelCase names and ISO 8601 `capturedAt` with no fractional seconds.
  5. `Rect.flippedFromCocoa`, `intersection`, `area`, `isClose` are unit-tested, including a display above the primary (negative y) and a non-intersecting case.

### T3: System protocols and fakes
- **Depends on:** T2
- **Build:** `SystemProtocols.swift`, exactly as in section 3, including `SystemServices.unavailable`. `MacSpaceTestSupport`:
  - `FakeDisplays`; `FakePermissions`; `FakeClock` (`sleep` advances `now`, counts sleeps).
  - `FakeWorkspace`: running apps, installed apps (bundle id/path → location), launch log; it can fail a launch. Launching adds a `RunningApp` and tells `FakeWindowSystem` to show the app's scripted windows after K sleeps.
  - `FakeWindowSystem`: per-pid window lists and z-order. It records every call as a `WindowOp` enum (`setPosition`, `setSize`, `setMinimized`, `setFullScreen`, `raise`) and applies it to its state. It can be told to fail an operation for a ref, to clamp sizes to a minimum, or to ignore position changes.
  - A `SystemServices.fake(...)` convenience initializer.
  - `LayoutBuilder` for compact layout construction in tests.
- **Files:** `Sources/MacSpaceCore/System/SystemProtocols.swift`, `Sources/MacSpaceTestSupport/Fakes.swift`, `Sources/MacSpaceTestSupport/LayoutBuilder.swift`, `Tests/MacSpaceCoreTests/FakesTests.swift`.
- **Acceptance criteria:**
  1. The public API matches section 3 (names, signatures). Any deviation is listed in the PR body with a reason.
  2. `SystemServices.unavailable` behaves as documented (test).
  3. Fakes tests show: launch → windows appear only after K `sleep` calls; the operation log records calls in order; a failure injected for one ref throws only for that ref; the size clamp is applied and visible through `frame(of:)`.
  4. Nothing in `MacSpaceTestSupport` is used by `macspace` or the `MacSpaceCLI` product code (check `Package.swift`).

### T4: Layout names and store
- **Depends on:** T2
- **Build:** `LayoutName(validating:)` per section 2. `LayoutStore` (`init(directory:)`; `static func defaultDirectory(environment:homeDirectory:) -> URL`, which honors `MACSPACE_LAYOUTS_DIR`; `exists`, `load`, `save(_:as:overwrite:)`, `delete`, `list() -> [LayoutListing]` where a listing is the name plus either a summary (capturedAt, app count, window count) or a `LayoutError`). Saves are atomic (`.atomic`) and create the directory with intermediates. `list` reads only `*.json` and sorts by name. `LayoutStoreError.alreadyExists(name)`.
- **Files:** `Sources/MacSpaceCore/Persistence/LayoutName.swift`, `Sources/MacSpaceCore/Persistence/LayoutStore.swift`, `Tests/MacSpaceCoreTests/LayoutNameTests.swift`, `Tests/MacSpaceCoreTests/LayoutStoreTests.swift`.
- **Acceptance criteria:**
  1. Valid examples: `work`, `Work-2.v1_final`, 100 characters. Invalid examples: empty, 101 characters, `a/b`, `../x`, `.hidden`, `a b`, `é`, `~`, and `a\b`.
  2. Store tests use a temporary directory: save → exists → load equals; save again without overwrite throws `alreadyExists` and leaves the file unchanged; with overwrite it replaces the file; delete → `notFound` on load; delete of a missing name throws `notFound`.
  3. `list` on a directory with two valid layouts, one invalid JSON file and one `.txt` file returns three listings, sorted, with the invalid one carrying its error. An empty or missing directory returns `[]`.
  4. `defaultDirectory` returns `<home>/Library/Application Support/macSpace/layouts`, or the env value when it is set.

### T5: Display mapping
- **Depends on:** T2
- **Build:** `DisplayMapper` per section 4.2: `target(for:among:) -> DisplayMapping` (saved, target, reason), `mapFrame(_:from:to:) -> Rect`, `clamp(_:to:) -> Rect`.
- **Files:** `Sources/MacSpaceCore/Restore/DisplayMapper.swift`, `Tests/MacSpaceCoreTests/DisplayMapperTests.swift`.
- **Acceptance criteria (SPEC AC4):** tests cover
  1. same display (same id, same visibleFrame): frame unchanged, including a frame partly off-screen (no clamp);
  2. same id, display moved in the arrangement (origin changed): translated;
  3. same id, resolution changed: scaled;
  4. id missing, same name present: mapped by name, with a preference for the same-size display when two share the name;
  5. display missing: mapped to main, with proportional scaling to a different-resolution main display (worked numeric example in the test);
  6. clamping: oversized frames are shrunk to the visible frame; frames off each edge are moved inside; displays at negative coordinates;
  7. the result after mapping to another display always lies fully inside the target `visibleFrame` (a table of at least 10 cases).

### T6: Window matching
- **Depends on:** T3
- **Build:** `WindowMatcher.match(saved: [WindowEntry], live: [LiveWindow]) -> WindowMatchResult` per section 4.3.
- **Files:** `Sources/MacSpaceCore/Restore/WindowMatcher.swift`, `Tests/MacSpaceCoreTests/WindowMatcherTests.swift`.
- **Acceptance criteria (SPEC AC5):** tests cover
  1. title match when the live order differs from the saved order;
  2. order fallback for windows whose titles changed;
  3. duplicate titles, paired in order;
  4. empty titles matched by order only (Q4);
  5. extra live windows, which are returned in `extraLive` and never paired;
  6. missing windows, which are reported in `unmatchedSaved`;
  7. non-standard live windows, which are ignored;
  8. each pair records `.title` or `.order`.

### T7: Capture assembly and service
- **Depends on:** T3
- **Build:** `LayoutAssembler.assemble(displays:apps:[(RunningApp, [LiveWindow])], zOrder:capturedAt:version:) -> Layout` per section 4.1. `CaptureService(services:now:).capture() throws -> Layout`: it reads the providers and calls the assembler. It throws `SystemError.permissionDenied` if `accessibilityTrusted()` is false. `windows(of:)` errors for one app are skipped and the app is kept with no windows; they never abort the capture.
- **Files:** `Sources/MacSpaceCore/Capture/LayoutAssembler.swift`, `Sources/MacSpaceCore/Capture/CaptureService.swift`, `Tests/MacSpaceCoreTests/CaptureTests.swift`.
- **Acceptance criteria:**
  1. Non-regular apps and non-standard or zero-size windows are excluded; a regular app without windows is included.
  2. Display assignment: a window spanning two displays goes to the larger overlap; a window entirely off-screen goes to main; `relativeFrame` is correct for a display at negative coordinates.
  3. Order: z-order entries order the matched windows; minimized and unlisted windows follow; the result is 0…n-1 with no gaps.
  4. `capturedAt` has no fractional seconds; `schemaVersion` is 1; `macspaceVersion` is the given version.
  5. The output of `assemble` passes `LayoutCodec` validation (encode then decode in the test).
  6. One app's `windows(of:)` throwing does not abort the capture.

### T8: Restore planner and plan rendering
- **Depends on:** T5, T6
- **Build:** `RestorePlan`, `AppPlan`, `WindowPlan`, `PlannedAction`, `RestorePlanner.plan(...)` and `RestorePlan.render()` per section 4.4.
- **Files:** `Sources/MacSpaceCore/Restore/RestorePlan.swift`, `Sources/MacSpaceCore/Restore/RestorePlanner.swift`, `Tests/MacSpaceCoreTests/RestorePlannerTests.swift`.
- **Acceptance criteria:**
  1. App status: running by bundle id; running by path when the bundle id is absent; launch when only installed; notFound when neither.
  2. Target frames equal `DisplayMapper` output, and they are **identical** whether the app is running or pending launch (the same layout planned twice with different running sets).
  3. The action order follows section 4.4 exactly (a test asserts the full action list for a layout with a hidden app, a minimized window, a full-screen window, a live full-screen window that must leave full screen, and two displays).
  4. Apps that are running but not in the layout produce no actions.
  5. `render()` is deterministic. A golden-text test covers one plan with every status: same display, name fallback and main fallback; launch; not found; unmatched window. The text includes the numbered action list.

### T9: Restore executor and report
- **Depends on:** T8
- **Build:** `RestoreExecutor(services:)`, `run(layout:timeout:) -> (plan: RestorePlan, report: RestoreReport)` per section 4.5, and `RestoreReport` with `render()` and `exitCode`.
- **Files:** `Sources/MacSpaceCore/Restore/RestoreExecutor.swift`, `Sources/MacSpaceCore/Restore/RestoreReport.swift`, `Tests/MacSpaceCoreTests/RestoreExecutorTests.swift`.
- **Acceptance criteria:**
  1. **SPEC AC6 core:** with every app already running, the `FakeWindowSystem` operation log maps 1:1, in order, onto the `plan.actions` that `RestorePlanner` returns for the same input (`place` maps to position, size, position).
  2. Launch: an app that is not running is launched, the executor waits until its windows appear (K sleeps), re-plans, and places them at the planned targets.
  3. Timeout: windows that never appear stop the wait at the deadline (via `FakeClock`; no real time). Those saved windows are reported unmatched, and the exit code is 4.
  4. The retry happens exactly once when a position is ignored; a still-wrong position is reported as not placed (exit 4). A size clamped by the app is a warning with exit 0.
  5. A failure injected into one window does not stop the other windows from being placed.
  6. App not found and a launch failure are reported; exit 4. Apps not in the layout receive no operations.
  7. Hidden/unhide, minimize and full-screen transitions are applied as planned (operation log assertions).
  8. A golden test for `report.render()` covers placed counts, unmatched, not placed, apps not found, permission problems and warnings.

### T10: CLI framework, list, show, delete, doctor
- **Depends on:** T3, T4
- **Build:**
  - Complete `CLIEnvironment`, `TextOutput` (a stdout/stderr implementation plus a `BufferOutput` for tests), `ExitStatus`, and `CLIRunner` (section 3 rules). Commands get the environment through a `CLIEnvironment.current` that the runner sets for the duration of a run.
  - The root registers **all** subcommands. `save`, `restore` and `export` are stubs that print "not implemented yet" to stderr and exit 1, each in its own file (T11/T12 replace those files only).
  - `list`: name, captured (local time, `yyyy-MM-dd HH:mm`), apps, windows. Invalid files are shown as `(invalid: <reason>)`. An empty store prints `No layouts saved.` Exit 0.
  - `show <name>`: layout header (captured date, macspace version, schema), displays (name, short id, main flag, frame, visible frame, scale), apps (name, bundle id, hidden flag) and their windows (order, quoted title, frame, display name, minimized/full-screen flags).
  - `delete <name>`: prints `Deleted layout '<name>'.`
  - `doctor`: Accessibility granted or not, with how to grant it (System Settings → Privacy & Security → Accessibility → enable the terminal app you run macspace from); Screen Recording "not required"; Automation for System Events state, "needed only for exported scripts and --contents". Exit 0 if Accessibility is granted, otherwise 2.
  - `LayoutFormatter` (Core) holds the list and show text, so formatting is unit-testable.
  - `main.swift`: build the `CLIEnvironment` with `SystemServices.unavailable`, a `LayoutStore` at `LayoutStore.defaultDirectory(environment: ProcessInfo.processInfo.environment, …)`, and real stdout/stderr. T13 replaces `.unavailable` with the live services.
  - README: a Commands section for list, show, delete and doctor, plus an exit-code table.
- **Files:** `Sources/MacSpaceCLI/**` (except T11/T12 command bodies later), `Sources/macspace/main.swift`, `Sources/MacSpaceCore/Present/LayoutFormatter.swift`, `Tests/MacSpaceCLITests/*`, `Tests/MacSpaceCoreTests/LayoutFormatterTests.swift`, `README.md`.
- **Acceptance criteria (SPEC AC8 for these commands):** CLI tests via `CLIRunner.run` with fakes and a temp store cover
  1. `--help` on root and on each of the 7 subcommands → 0; `--version` → 0;
  2. unknown subcommand or option → 1; an invalid name (`show a/b`) → 1;
  3. `show missing` → 3; `show <newer-schema fixture>` → 3 with the upgrade message; `show <valid>` → 0 with golden text;
  4. `list` on empty, mixed-validity and valid stores (golden text);
  5. `delete` existing → 0 and the file is gone; `delete missing` → 3;
  6. `doctor` with Accessibility denied → 2, with granting instructions on stdout; granted → 0; the Automation state is printed for each `PermissionState`.
  7. Normal output goes to stdout and errors go to stderr (asserted).

### T11: save and restore commands
- **Depends on:** T7, T9, T10
- **Build:** `save <name> [--force]` (permission check → exit 2; name check → 1; exists without `--force` → 1 with a hint; capture; store; prints `Saved layout '<name>': A apps, W windows, D displays → <path>`). `restore <name> [--dry-run] [--timeout <seconds>]` (permission → 2; load → 3; `--timeout` must be a number > 0, default 20, otherwise 1; `--dry-run` prints `plan.render()` and exits 0 (Q6); otherwise runs `RestoreExecutor`, prints the report and returns its exit code). README sections for save and restore.
- **Files:** `Sources/MacSpaceCLI/Commands/SaveCommand.swift`, `Sources/MacSpaceCLI/Commands/RestoreCommand.swift`, `Tests/MacSpaceCLITests/SaveCommandTests.swift`, `Tests/MacSpaceCLITests/RestoreCommandTests.swift`, `README.md`.
- **Acceptance criteria (SPEC AC6, AC8):**
  1. `save` exit codes 0 / 1 (exists, bad name) / 2; `--force` overwrites. The saved file decodes and matches the fake system state.
  2. `restore` exit codes 0 / 2 / 3 (missing, invalid, newer schema) / 4 (an unmatched window; an app not found); `--timeout 0`, `-1` and `abc` → 1.
  3. **AC6 at CLI level:** for the same fakes, the `--dry-run` output equals `plan.render()`, and a following real `restore` produces an operation log matching that plan's actions (all apps running). For a launch case, the target frames in the dry-run text equal the frames actually set.
  4. `restore --dry-run` performs no `WindowSystem` write and no launch (the operation log is empty).
  5. Save, then restore against the same fake state → exit 0, with every window placed at its saved frame.

### T12: Export (zsh and AppleScript)
- **Depends on:** T2, T10
- **Build:** `ScriptExporter.generate(layout:name:format:) -> String` and `ScriptQuoting` per section 4.6 and D12/D13. `export <name> [--format zsh|applescript] [--output <path>]`: stdout by default; with `--output`, write the file (0755 for zsh) and print `Wrote <path>`; an unknown format → 1; missing → 3. `scripts/check-export.sh` and CI step 9 (section 7). Extra valid fixtures may be added if needed. README Export section, including the limitations.
- **Files:** `Sources/MacSpaceCore/Export/ScriptExporter.swift`, `Sources/MacSpaceCore/Export/ScriptQuoting.swift`, `Sources/MacSpaceCLI/Commands/ExportCommand.swift`, `Tests/MacSpaceCoreTests/ScriptExporterTests.swift`, `Tests/MacSpaceCLITests/ExportCommandTests.swift`, `scripts/check-export.sh`, `.github/workflows/ci.yml` (step 9 only), `Tests/MacSpaceCoreTests/Fixtures/layouts/valid/*` (additions only), `README.md`.
- **Acceptance criteria (SPEC AC7):**
  1. XCTest: for every valid fixture, the generated zsh passes `/bin/zsh -n` and the generated AppleScript passes `/usr/bin/osacompile -o <tmp>` (run through `Process`), including `hostile-strings.json`.
  2. CI step 9 runs and is green. The tester points to the log lines showing one `zsh -n` and one `osacompile` per fixture.
  3. Scripts contain no `tell application "` other than `"System Events"` (grep test), and use `open -b` with the bundle id.
  4. The header comment lists every limitation in section 4.6 and the layout name and date.
  5. Quoting unit tests: shell single quotes and AppleScript escapes for `'`, `"`, `\`, `$`, backticks and newlines.
  6. Golden test for one small layout in each format.
  7. CLI tests: default format zsh to stdout → 0; `--output` writes a file with mode 0755 → 0; `--format applescript` → 0; `--format bash` → 1; missing → 3; newer schema → 3.

### T13: Live system layer, capture side, and doctor  **[OWNER APPROVAL BEFORE MERGE]**
- **Depends on:** T11
- **Build (`MacSpaceSystem`, thin; no logic beyond translation):**
  - `ScreenDisplayProvider`: `NSScreen.screens` → `CGDirectDisplayID` (`deviceDescription["NSScreenNumber"]`), `frame` = `CGDisplayBounds`, `visibleFrame` = the NSScreen `visibleFrame` flipped with `Rect.flippedFromCocoa(primaryHeight:)`, where the primary is the screen whose Cocoa origin is (0,0); `id` = `CGDisplayCreateUUIDFromDisplayID` string; `name` = `localizedName`; `scale` = `backingScaleFactor`; `isMain` = `CGDisplayIsMain`. (Risk note in section 8 about `NSApplication.shared`.)
  - `WorkspaceAppProvider` (read side): `runningApplications` → `RunningApp` (`activationPolicy == .regular`, `localizedName`, `bundleIdentifier`, `bundleURL.path`, `isHidden`); `locateApp` via `urlForApplication(withBundleIdentifier:)` then path existence. `launch`/`setHidden`/`activate` throw `SystemError.notImplemented` (T14 fills them).
  - `AXWindowSystem` (read side): `AXUIElementCreateApplication`, messaging timeout 1.0 s, `kAXWindowsAttribute`; per window title, position, size, subrole == `kAXStandardWindowSubrole`, `kAXMinimizedAttribute`, `"AXFullScreen"`; a `WindowRef` registry mapping refs to `AXUIElement`s; `frame(of:)`. `frontToBackFrames` via `CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)`, layer 0, pid plus bounds only. AX errors map to `SystemError` (`kAXErrorAPIDisabled` → `.permissionDenied`). Write methods throw `.notImplemented`.
  - `LivePermissionChecker`: `AXIsProcessTrustedWithOptions` with the prompt off; `AEDeterminePermissionToAutomateTarget(…, askUserIfNeeded: false)` for `com.apple.systemevents`, mapping noErr → granted, -1743 → denied, -1744 → notDetermined, anything else → unknown.
  - `RunLoopClock` (D4), `LiveServices.make() -> SystemServices`, `main.swift` wiring.
  - `docs/OWNER_GUIDE.md` (new): install, granting Accessibility to the terminal, where layouts live, and **Checklist T13 (capture)**.
- **Files:** `Sources/MacSpaceSystem/*`, `Sources/macspace/main.swift`, `docs/OWNER_GUIDE.md`, `README.md` (Permissions section).
- **Acceptance criteria:**
  1. `ci` is green. No file in `MacSpaceSystem` contains branching logic beyond error mapping and attribute decoding (reviewer check); there is no logic duplicated from Core.
  2. Owner guide checklist T13 exists and has steps with expected results for at least: `doctor` without the permission (exit 2, instructions) and with it (exit 0, Screen Recording "not required"); `save` with ≥ 3 apps across 2 monitors; `show` reports both displays with correct names and plausible frames, each window on the right display, correct titles **without** Screen Recording granted, minimized, hidden and full-screen flags (where reported), and z-order (frontmost window = order 0); the file exists at the documented path; `save` again without `--force` → exit 1; `list` shows the layout; `restore --dry-run` produces a sensible plan.
  3. The owner runs checklist T13 and records the results on the PR before merge.

### T14: Live system layer, restore side  **[OWNER APPROVAL BEFORE MERGE]**
- **Depends on:** T13
- **Build:** fill in the write side:
  - `AXWindowSystem`: `setPosition`/`setSize` via `AXValueCreate` + `AXUIElementSetAttributeValue`; `setMinimized`; `setFullScreen` (`"AXFullScreen"`); `raise` (`kAXRaiseAction`). Turn off `AXEnhancedUserInterface` on the app element around writes and restore its previous value afterwards.
  - `WorkspaceAppProvider`: `launch` via `NSWorkspace.openApplication(at:configuration:)` with `activates = false`, waiting on the completion handler for up to 10 s; `setHidden` via `hide()`/`unhide()`; `activate` via `NSRunningApplication.activate()`.
  - Owner guide **Checklist T14 (restore)**.
- **Files:** `Sources/MacSpaceSystem/AXWindowSystem.swift`, `Sources/MacSpaceSystem/WorkspaceAppProvider.swift`, `docs/OWNER_GUIDE.md`.
- **Acceptance criteria:**
  1. `ci` is green; the reviewer confirms the write methods are one-to-one translations (the logic stays in `RestoreExecutor`).
  2. Checklist T14 exists and has steps with expected results for at least: move windows around, then `restore` → windows return to their frames (exit 0); quit the apps, then `restore` → apps launch and windows are placed within `--timeout`; a minimized window comes back minimized; a hidden app comes back hidden; a full-screen window re-enters full screen (best effort, note the result); front-to-back order matches (best effort); an app that is running but not in the layout is untouched; an edited layout with a fake bundle id → reported "not found", exit 4; a window closed before the restore → reported unmatched, exit 4; `--dry-run` output matches what the real restore then does.
  3. The owner runs checklist T14 and records the results on the PR before merge.

### T15: README, owner guide and end-to-end check  **[OWNER APPROVAL BEFORE MERGE]**
- **Depends on:** T12, T14
- **Build:** the final `README.md` (SPEC AC10): what it does, requirements (macOS 14+, Xcode 15+ or Swift 5.9 toolchain), build, install and uninstall (D15), permissions (Accessibility for the terminal; Screen Recording not required; Automation for exported scripts), all commands and options with examples, exit codes, the layout file location and format summary (section 2), `MACSPACE_LAYOUTS_DIR`, and known limitations (Spaces, full screen, app quirks, exported-script limits, no window creation). `docs/OWNER_GUIDE.md` **Checklist T15 (end-to-end, SPEC AC9)**: (a) save with ≥ 3 apps across 2 monitors, quit the apps, restore, and compare frames against `show`; (b) unplug one monitor, restore, and check that windows from it land on the remaining monitor, scaled and fully visible, with `--dry-run` showing the fallback reason; (c) plug it back in, restore → original frames; (d) export zsh and AppleScript, run each on the 2-monitor setup with the apps quit, and confirm the windows are placed (best effort). Add a SPEC traceability table (section 10, pointing to test files and checklist steps).
- **Files:** `README.md`, `docs/OWNER_GUIDE.md`.
- **Acceptance criteria:**
  1. Every command in the README matches the implemented CLI (tester compares with the `--help` text in the CLI tests and source).
  2. The traceability table covers SPEC AC1–AC10.
  3. The owner runs checklist T15 and records the results on the PR before merge. This closes SPEC AC9.
  4. The PR is Markdown-only, so CI is skipped by design.

---

## 12. Phase 2: window contents (SPEC Goal 5), outline only

**Not dispatched until the owner answers Q1.** The architect then expands this section (interfaces and acceptance criteria) in a follow-up plan PR. This sketch only constrains Phase 1 so that nothing needs undoing.

Design sketch:
- `save --contents` turns on the adapters for apps that have one. Without the flag, behaviour is exactly Phase 1.
- `WindowEntry.contents: WindowContents?` (optional, additive, no schema bump; D14). `WindowContents` has an `adapter` id plus typed optional payloads: `folderPath` (Finder), `tabs: [url]` + `activeTab` (browsers), `workingDirectory` (Terminal).
- A `ContentAdapter` protocol in Core: a capture script and a parse function, a restore script generator, and matching of the adapter's windows to captured windows by bounds, then title. A `ScriptRunner` protocol executes AppleScript. The live runner uses `NSAppleScript` in-process, so the Automation prompt attributes to the terminal app. Each adapter call has a timeout.
- Isolation: every adapter call is wrapped. A failure becomes a warning in the report and never changes window placement. Whether adapter failures affect the exit code (4 or not) is to be decided with the owner in the Phase 2 plan.
- Restore order: contents are applied after the core placement, into **matched** windows only. No new windows are created (SPEC Out of scope); browser tabs are added to a matched window, and existing tabs are never closed (to be confirmed).
- `doctor` lists the Automation state for each adapter app.
- Terminal note: sending `cd` into a tab is only safe when the tab is not `busy`. Busy tabs are skipped with a warning.

Provisional tasks:

| Task | Content | Owner approval |
|---|---|---|
| C1 | Adapter framework: `contents` model and codec, `ContentAdapter`/`ScriptRunner` protocols, fakes, `--contents` flag, isolation, report and doctor lines. Unit and CLI tests only. | no |
| C2 | Finder adapter (folder per window) + owner checklist | **yes** |
| C3 | Safari adapter (tab URLs per window) + owner checklist | **yes** |
| C4 | Terminal adapter (working directory per window) + owner checklist | **yes** |
| C5 | Google Chrome adapter (tab URLs per window) + owner checklist | **yes** |

Open questions for Phase 2 (in addition to Q1): Should adapter failures make `restore` exit 4? Should browser tabs be appended to the matched window, or should the window's tabs be replaced when it is a fresh launch? Should `export` include contents (each adapter would need an AppleScript generator)? Default: no for v1.
