import MacSpaceCore
import MacSpaceTestSupport
import XCTest

final class RestoreCommandTests: XCTestCase {
    /// A harness whose fake machine is in the saved state, with that state saved as `name`.
    private func savedHarness(_ name: String = "work", accessibility: Bool = true) throws -> CLIHarness {
        let h = try CLIHarness(accessibility: accessibility)
        CLIScene.populate(h)
        if accessibility {
            XCTAssertEqual(h.run(["save", name]).code, 0)
        } else {
            h.system.permissions.accessibility = true
            XCTAssertEqual(h.run(["save", name]).code, 0)
            h.system.permissions.accessibility = false
        }
        return h
    }

    /// The plan for the harness's current fake state, built independently of the command.
    private func plan(_ h: CLIHarness, _ name: String = "work") throws -> RestorePlan {
        let sys = h.system
        var live: [Int32: [LiveWindow]] = [:]
        for app in sys.workspace.apps { live[app.pid] = (try? sys.windows.windows(of: app.pid)) ?? [] }
        return RestorePlanner.plan(
            layout: try h.store.load(LayoutName(validating: name)), displays: sys.displays.displays,
            running: sys.workspace.apps, liveWindows: live,
            locate: { sys.workspace.locateApp(bundleId: $0, bundlePath: $1) })
    }

    /// The window operations a plan stands for (`place` is position, size, position).
    private func expectedOperations(_ actions: [PlannedAction]) -> [WindowOp] {
        var ops: [WindowOp] = []
        for action in actions {
            switch action {
            case .launch, .unhide, .hide: break
            case .exitFullScreen(let w): ops.append(.setFullScreen(w.ref, false))
            case .enterFullScreen(let w): ops.append(.setFullScreen(w.ref, true))
            case .unminimize(let w): ops.append(.setMinimized(w.ref, false))
            case .minimize(let w): ops.append(.setMinimized(w.ref, true))
            case .raise(let w): ops.append(.raise(w.ref))
            case .place(let w, let f):
                ops.append(.setPosition(w.ref, x: f.x, y: f.y))
                ops.append(.setSize(w.ref, width: f.width, height: f.height))
                ops.append(.setPosition(w.ref, x: f.x, y: f.y))
            }
        }
        return ops
    }

    private func expectedHidden(_ actions: [PlannedAction]) -> [FakeWorkspace.HiddenCall] {
        actions.compactMap { action in
            switch action {
            case .hide(let app): return app.pid.map { FakeWorkspace.HiddenCall(pid: $0, hidden: true) }
            case .unhide(let app): return app.pid.map { FakeWorkspace.HiddenCall(pid: $0, hidden: false) }
            default: return nil
            }
        }
    }

    /// Writes a layout with Mail (not running) into the store and makes Mail installable.
    private func mailLayoutHarness(name: String = "mail", installed: Bool = true, windowsAppear: Bool = true) throws
        -> CLIHarness
    {
        let h = try CLIHarness()
        let sys = h.system
        sys.displays.displays = LayoutBuilder.twoDisplays().displays
        let builder = LayoutBuilder.twoDisplays().app(
            "Mail", bundleId: "com.apple.mail",
            windows: [
                LayoutBuilder.window("Inbox", x: 200, y: 150, width: 900, height: 650, order: 0),
                LayoutBuilder.window(
                    "Draft", x: 1700, y: 0, width: 700, height: 500, displayId: LayoutBuilder.sideDisplayId,
                    displayOrigin: (1512, -200), order: 1),
            ])
        try h.save(name, builder)
        if installed {
            let shown =
                windowsAppear
                ? [
                    sys.windows.makeWindow(title: "Inbox", frame: Rect(x: 1, y: 1, width: 400, height: 300)),
                    sys.windows.makeWindow(title: "Draft", frame: Rect(x: 2, y: 2, width: 400, height: 300)),
                ] : []
            sys.workspace.installed = [
                FakeWorkspace.InstalledApp(
                    name: "Mail", bundleId: "com.apple.mail", path: "/Applications/Mail.app", windows: shown)
            ]
        }
        return h
    }

    private func assertNoWrites(_ h: CLIHarness, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(h.system.windows.operations, [], file: file, line: line)
        XCTAssertEqual(h.system.workspace.hiddenLog, [], file: file, line: line)
        XCTAssertEqual(h.system.workspace.launchLog, [], file: file, line: line)
        XCTAssertEqual(h.system.workspace.activateLog, [], file: file, line: line)
    }

    // MARK: AC2: exit codes

    func testRestoreExitsZeroAndPrintsTheReport() throws {
        let h = try savedHarness()
        CLIScene.scramble(h)
        let result = h.run(["restore", "work"])
        XCTAssertEqual(result.code, 0)
        XCTAssertEqual(result.err, "")
        XCTAssertTrue(result.out.contains("Windows placed: 3 of 3"))
        XCTAssertTrue(result.out.hasSuffix("Result: complete\n"))
    }

    func testMissingAccessibilityExitsTwoForRestoreAndDryRun() throws {
        let h = try savedHarness(accessibility: false)
        for arguments in [["restore", "work"], ["restore", "work", "--dry-run"]] {
            let result = h.run(arguments)
            XCTAssertEqual(result.code, 2, arguments.joined(separator: " "))
            XCTAssertEqual(result.out, "")
            XCTAssertTrue(result.err.contains("Accessibility"))
        }
        assertNoWrites(h)
    }

    func testMissingLayoutExitsThree() throws {
        let h = try CLIHarness()
        let result = h.run(["restore", "nope"])
        XCTAssertEqual(result.code, 3)
        XCTAssertEqual(result.out, "")
        XCTAssertTrue(result.err.contains("nope"))
    }

    func testInvalidLayoutExitsThree() throws {
        let h = try CLIHarness()
        try h.writeRaw("broken", "this is not json")
        for arguments in [["restore", "broken"], ["restore", "broken", "--dry-run"]] {
            let result = h.run(arguments)
            XCTAssertEqual(result.code, 3)
            XCTAssertEqual(result.out, "")
            XCTAssertFalse(result.err.isEmpty)
        }
        assertNoWrites(h)
    }

    func testNewerSchemaExitsThreeNamingTheLayoutAndTheUpgrade() throws {
        let h = try CLIHarness()
        try h.writeSchemaVersion(2, as: "future")
        let result = h.run(["restore", "future"])
        XCTAssertEqual(result.code, 3)
        XCTAssertEqual(result.out, "")
        XCTAssertTrue(result.err.hasPrefix("layout 'future': "))
        XCTAssertTrue(result.err.contains("Upgrade macspace"))
    }

    func testAnAppThatIsNotFoundExitsFour() throws {
        let h = try mailLayoutHarness(installed: false)
        let result = h.run(["restore", "mail"])
        XCTAssertEqual(result.code, 4)
        XCTAssertEqual(result.err, "")
        XCTAssertTrue(result.out.contains("Apps not found (1):"))
        XCTAssertTrue(result.out.contains("Mail"))
        XCTAssertTrue(result.out.hasSuffix("Result: incomplete (exit code 4)\n"))
    }

    func testAnUnmatchedWindowExitsFour() throws {
        let h = try savedHarness()
        CLIScene.scramble(h)
        h.system.windows.setWindows(
            pid: CLIScene.safariPid,
            [h.system.windows.makeWindow(title: "Apple", frame: Rect(x: 1, y: 1, width: 100, height: 100))])
        let result = h.run(["restore", "work"])
        XCTAssertEqual(result.code, 4)
        XCTAssertTrue(result.out.contains("Windows not matched (1):"))
        XCTAssertTrue(result.out.contains("Windows placed: 2 of 3"))
    }

    func testTimeoutDefaultsToTwentySecondsAndExitsFour() throws {
        // Mail launches but never shows its windows: the wait runs to the deadline, on the fake clock.
        let h = try mailLayoutHarness(windowsAppear: false)
        let result = h.run(["restore", "mail"])
        XCTAssertEqual(result.code, 4)
        XCTAssertEqual(h.system.clock.now(), 20, accuracy: 0.001)
        XCTAssertEqual(h.system.workspace.launchLog, [AppLocation(path: "/Applications/Mail.app")])
        XCTAssertTrue(result.out.contains("Windows not matched (2):"))
        XCTAssertTrue(result.out.contains("Windows placed: 0 of 2"))
    }

    func testTimeoutOptionSetsTheWait() throws {
        let h = try mailLayoutHarness(windowsAppear: false)
        let result = h.run(["restore", "mail", "--timeout", "3"])
        XCTAssertEqual(result.code, 4)
        XCTAssertEqual(h.system.clock.now(), 3, accuracy: 0.001)
    }

    func testAFractionalTimeoutIsAccepted() throws {
        let h = try mailLayoutHarness(windowsAppear: false)
        XCTAssertEqual(h.run(["restore", "mail", "--timeout=0.5"]).code, 4)
        XCTAssertEqual(h.system.clock.now(), 0.5, accuracy: 0.001)
    }

    func testALaunchedAppWithEnoughTimeIsPlacedAndExitsZero() throws {
        let h = try mailLayoutHarness()
        h.system.workspace.launchDelaySleeps = 4
        let result = h.run(["restore", "mail", "--timeout", "5"])
        XCTAssertEqual(result.code, 0)
        XCTAssertTrue(result.out.contains("Windows placed: 2 of 2"))
        let pid = try XCTUnwrap(h.system.workspace.apps.first { $0.name == "Mail" }).pid
        let frames = Dictionary(
            uniqueKeysWithValues: try h.system.windows.windows(of: pid).map { ($0.title, $0.frame) })
        XCTAssertEqual(frames["Inbox"], Rect(x: 200, y: 150, width: 900, height: 650))
        XCTAssertEqual(frames["Draft"], Rect(x: 1700, y: 0, width: 700, height: 500))
    }

    func testBadTimeoutsExitOneAndDoNothing() throws {
        let h = try savedHarness()
        CLIScene.scramble(h)
        for bad in ["0", "-1", "abc", "", "nan", "inf", "-0.5", "1e999"] {
            let result = h.run(["restore", "work", "--timeout", bad])
            XCTAssertEqual(result.code, 1, "--timeout '\(bad)'")
            XCTAssertEqual(result.out, "", bad)
            XCTAssertTrue(result.err.contains("--timeout"), bad)
        }
        let equals = h.run(["restore", "work", "--timeout=-1"])
        XCTAssertEqual(equals.code, 1)
        assertNoWrites(h)
    }

    func testInvalidNameExitsOne() throws {
        let h = try CLIHarness()
        let result = h.run(["restore", "a/b"])
        XCTAssertEqual(result.code, 1)
        XCTAssertEqual(result.out, "")
        XCTAssertTrue(result.err.contains("a/b"))
    }

    // MARK: AC3: AC6 at CLI level

    func testDryRunOutputEqualsPlanRenderAndARealRestoreFollowsThatPlan() throws {
        let h = try savedHarness()
        CLIScene.scramble(h)
        let expected = try plan(h)
        XCTAssertFalse(expected.actions.isEmpty)

        let dry = h.run(["restore", "work", "--dry-run"])
        XCTAssertEqual(dry.code, 0)
        XCTAssertEqual(dry.err, "")
        XCTAssertEqual(dry.out, expected.render())
        assertNoWrites(h)

        let real = h.run(["restore", "work"])
        XCTAssertEqual(real.code, 0)
        XCTAssertEqual(h.system.windows.operations, expectedOperations(expected.actions))
        XCTAssertEqual(h.system.workspace.hiddenLog, expectedHidden(expected.actions))
    }

    func testDryRunTargetFramesEqualTheFramesActuallySetWhenAnAppIsLaunched() throws {
        let h = try mailLayoutHarness()
        let expected = try plan(h, "mail")
        let dry = h.run(["restore", "mail", "--dry-run"])
        XCTAssertEqual(dry.code, 0)
        XCTAssertEqual(dry.out, expected.render())
        XCTAssertTrue(dry.out.contains("200,150 900x650"))
        XCTAssertTrue(dry.out.contains("1700,0 700x500"))
        assertNoWrites(h)

        XCTAssertEqual(h.run(["restore", "mail"]).code, 0)
        // Before the launch the plan has no `place` actions yet; its per-window target frames are what gets set.
        let planned = expected.apps.flatMap(\.windows).map(\.targetFrame)
        XCTAssertEqual(planned.count, 2)
        // Each `place` is position, size, position (raises and the like are left out).
        let calls = h.system.windows.operations.filter {
            switch $0 {
            case .setPosition, .setSize: return true
            default: return false
            }
        }
        XCTAssertEqual(calls.count, 6)
        var applied: [Rect] = []
        for start in stride(from: 0, to: calls.count - 2, by: 3) {
            guard case .setPosition(_, let x, let y) = calls[start],
                case .setSize(_, let w, let hgt) = calls[start + 1],
                case .setPosition(_, let x2, let y2) = calls[start + 2]
            else { return XCTFail("expected position, size, position at \(start)") }
            XCTAssertEqual([x, y], [x2, y2])
            applied.append(Rect(x: x, y: y, width: w, height: hgt))
        }
        XCTAssertEqual(applied.sorted { $0.x < $1.x }, planned.sorted { $0.x < $1.x })
    }

    // MARK: AC4: dry run is read-only

    func testDryRunMakesNoWindowWriteAndNoLaunch() throws {
        let h = try mailLayoutHarness()
        let before = (h.system.workspace.apps, h.system.clock.now())
        let result = h.run(["restore", "mail", "--dry-run"])
        XCTAssertEqual(result.code, 0)
        XCTAssertTrue(result.out.contains("launch"))
        assertNoWrites(h)
        XCTAssertEqual(h.system.workspace.apps, before.0)
        XCTAssertEqual(h.system.clock.now(), before.1)
    }

    func testDryRunExitsZeroEvenWhenAppsAreNotFound() throws {
        let h = try mailLayoutHarness(installed: false)
        let result = h.run(["restore", "mail", "--dry-run"])
        XCTAssertEqual(result.code, 0)
        XCTAssertEqual(result.out, try plan(h, "mail").render())
        assertNoWrites(h)
    }

    func testDryRunIgnoresAnInvalidTimeoutOnlyByRejectingIt() throws {
        let h = try savedHarness()
        XCTAssertEqual(h.run(["restore", "work", "--dry-run", "--timeout", "0"]).code, 1)
        XCTAssertEqual(h.run(["restore", "work", "--dry-run", "--timeout", "2"]).code, 0)
    }

    // MARK: AC5: save, then restore

    func testSaveThenRestoreAgainstTheSameStateExitsZeroAndPlacesEveryWindowAtItsSavedFrame() throws {
        let h = try CLIHarness()
        CLIScene.populate(h)
        XCTAssertEqual(h.run(["save", "round"]).code, 0)
        CLIScene.scramble(h)
        XCTAssertNotEqual(try CLIScene.liveFrames(h), CLIScene.frames)

        let result = h.run(["restore", "round"])
        XCTAssertEqual(result.code, 0)
        XCTAssertEqual(try CLIScene.liveFrames(h), CLIScene.frames)
        XCTAssertTrue(result.out.contains("Windows placed: 3 of 3"))
    }

    func testRestoreDoesNotTouchAppsThatAreNotInTheLayout() throws {
        let h = try savedHarness()
        CLIScene.scramble(h)
        h.system.workspace.apps.append(
            RunningApp(
                pid: 300, name: "Other", bundleId: "com.other", bundlePath: "/Applications/Other.app", hidden: false,
                isRegular: true))
        let other = h.system.windows.makeWindow(title: "Other", frame: Rect(x: 9, y: 9, width: 90, height: 90))
        h.system.windows.setWindows(pid: 300, [other])
        XCTAssertEqual(h.run(["restore", "work"]).code, 0)
        XCTAssertFalse(h.system.windows.operations.contains { $0.window == other.ref })
    }

    func testRestoreHelpMentionsDryRunAndTimeout() throws {
        let result = try CLIHarness().run(["restore", "--help"])
        XCTAssertEqual(result.code, 0)
        XCTAssertTrue(result.out.contains("--dry-run"))
        XCTAssertTrue(result.out.contains("--timeout"))
    }
}
