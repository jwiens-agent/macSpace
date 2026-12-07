import MacSpaceCore
import MacSpaceTestSupport
import XCTest

final class FakesTests: XCTestCase {
    private let frameA = Rect(x: 0, y: 0, width: 800, height: 600)

    private func assertThrows<T>(
        _ expected: SystemError,
        _ expression: @autoclosure () throws -> T,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        XCTAssertThrowsError(try expression(), file: file, line: line) { error in
            XCTAssertEqual(error as? SystemError, expected, file: file, line: line)
        }
    }

    // MARK: SystemServices.unavailable

    func testUnavailableReportsNothingAndNoPermission() {
        let services = SystemServices.unavailable
        XCTAssertEqual(services.displays.currentDisplays(), [])
        XCTAssertEqual(services.workspace.runningApps(), [])
        XCTAssertNil(services.workspace.locateApp(bundleId: "com.apple.Safari", bundlePath: "/Applications/Safari.app"))
        XCTAssertEqual(services.windows.frontToBackFrames(), [])
        XCTAssertFalse(services.permissions.accessibilityTrusted())
    }

    func testUnavailableThrowsNotImplementedForEveryOtherCall() {
        let services = SystemServices.unavailable
        let ref = WindowRef(raw: 1)
        func isNotImplemented(_ error: Error) -> Bool {
            guard let systemError = error as? SystemError else { return false }
            switch systemError {
            case .notImplemented: return true
            default: return false
            }
        }
        let calls: [(String, () throws -> Void)] = [
            ("launch", { _ = try services.workspace.launch(AppLocation(path: "/x.app")) }),
            ("setHidden", { try services.workspace.setHidden(pid: 1, true) }),
            ("activate", { try services.workspace.activate(pid: 1) }),
            ("windows(of:)", { _ = try services.windows.windows(of: 1) }),
            ("frame(of:)", { _ = try services.windows.frame(of: ref) }),
            ("setPosition", { try services.windows.setPosition(ref, x: 0, y: 0) }),
            ("setSize", { try services.windows.setSize(ref, width: 1, height: 1) }),
            ("setMinimized", { try services.windows.setMinimized(ref, true) }),
            ("setFullScreen", { try services.windows.setFullScreen(ref, true) }),
            ("raise", { try services.windows.raise(ref) }),
        ]
        for (name, call) in calls {
            XCTAssertThrowsError(try call(), name) { XCTAssertTrue(isNotImplemented($0), "\(name): \($0)") }
        }
    }

    func testUnavailableClockMovesForward() {
        let clock = SystemServices.unavailable.clock
        let before = clock.now()
        clock.sleep(0.001)
        XCTAssertGreaterThanOrEqual(clock.now(), before)
    }

    // MARK: Clock and launch timing

    func testFakeClockSleepAdvancesTimeAndCounts() {
        let clock = FakeClock(start: 10)
        clock.sleep(0.5)
        clock.sleep(1.5)
        XCTAssertEqual(clock.now(), 12, accuracy: 1e-9)
        XCTAssertEqual(clock.sleepCount, 2)
        XCTAssertEqual(clock.sleeps, [0.5, 1.5])
    }

    func testLaunchedAppWindowsAppearOnlyAfterKSleeps() throws {
        let system = FakeSystem(launchDelaySleeps: 3)
        let template = system.windows.makeWindow(title: "Doc", frame: frameA)
        system.workspace.installed = [
            .init(name: "Notes", bundleId: "com.apple.Notes", path: "/Applications/Notes.app", windows: [template])
        ]
        let location = try XCTUnwrap(system.workspace.locateApp(bundleId: "com.apple.Notes", bundlePath: nil))
        let pid = try system.workspace.launch(location)

        XCTAssertEqual(system.workspace.runningApps().map(\.pid), [pid])
        XCTAssertEqual(try system.windows.windows(of: pid), [], "no windows before any sleep")
        system.clock.sleep(0.1)
        system.clock.sleep(0.1)
        XCTAssertEqual(try system.windows.windows(of: pid), [], "still none after K-1 sleeps")
        system.clock.sleep(0.1)
        let shown = try system.windows.windows(of: pid)
        XCTAssertEqual(shown.map(\.title), ["Doc"])
        XCTAssertEqual(shown.first?.frame, frameA)
        XCTAssertEqual(system.clock.sleepCount, 3)
    }

    func testZeroDelayShowsWindowsImmediately() throws {
        let system = FakeSystem()
        let template = system.windows.makeWindow(title: "Doc", frame: frameA)
        system.workspace.installed = [.init(name: "Notes", bundleId: nil, path: "/N.app", windows: [template])]
        let pid = try system.workspace.launch(AppLocation(path: "/N.app"))
        XCTAssertEqual(try system.windows.windows(of: pid).count, 1)
    }

    func testRelaunchGivesEachLaunchFreshRefs() throws {
        let system = FakeSystem()
        let template = system.windows.makeWindow(title: "Doc", frame: frameA)
        system.workspace.installed = [.init(name: "Notes", bundleId: nil, path: "/N.app", windows: [template])]
        let first = try system.workspace.launch(AppLocation(path: "/N.app"))
        let second = try system.workspace.launch(AppLocation(path: "/N.app"))
        XCTAssertNotEqual(first, second)
        let refs = try system.windows.windows(of: first).map(\.ref) + system.windows.windows(of: second).map(\.ref)
        XCTAssertEqual(Set(refs).count, 2)
    }

    // MARK: Workspace

    func testLocateAppPrefersBundleIdThenPathThenNil() {
        let system = FakeSystem()
        system.workspace.installed = [
            .init(name: "A", bundleId: "com.a", path: "/Applications/A.app"),
            .init(name: "B", bundleId: "com.b", path: "/Applications/B.app"),
        ]
        let workspace = system.workspace
        XCTAssertEqual(
            workspace.locateApp(bundleId: "com.b", bundlePath: "/Applications/A.app"),
            AppLocation(path: "/Applications/B.app"),
            "bundle id wins over path"
        )
        XCTAssertEqual(
            workspace.locateApp(bundleId: "com.unknown", bundlePath: "/Applications/A.app"),
            AppLocation(path: "/Applications/A.app"),
            "path is the fallback"
        )
        XCTAssertNil(workspace.locateApp(bundleId: "com.unknown", bundlePath: "/Applications/Gone.app"))
        XCTAssertNil(workspace.locateApp(bundleId: nil, bundlePath: nil))
    }

    func testLaunchLogAndInjectedLaunchFailure() throws {
        let system = FakeSystem()
        system.workspace.installed = [
            .init(name: "A", bundleId: "com.a", path: "/A.app"),
            .init(name: "B", bundleId: "com.b", path: "/B.app"),
        ]
        system.workspace.launchFailures["/B.app"] = .launchFailed("cannot open B")
        _ = try system.workspace.launch(AppLocation(path: "/A.app"))
        assertThrows(.launchFailed("cannot open B"), try system.workspace.launch(AppLocation(path: "/B.app")))
        assertThrows(.launchFailed("no app at /C.app"), try system.workspace.launch(AppLocation(path: "/C.app")))
        XCTAssertEqual(system.workspace.launchLog.map(\.path), ["/A.app", "/B.app", "/C.app"])
        XCTAssertEqual(system.workspace.runningApps().map(\.name), ["A"])
        XCTAssertEqual(system.workspace.runningApps().first?.isRegular, true)
    }

    func testSetHiddenAndActivate() throws {
        let system = FakeSystem()
        system.workspace.installed = [.init(name: "A", bundleId: "com.a", path: "/A.app")]
        let pid = try system.workspace.launch(AppLocation(path: "/A.app"))
        try system.workspace.setHidden(pid: pid, true)
        try system.workspace.activate(pid: pid)
        XCTAssertEqual(system.workspace.runningApps().first?.hidden, true)
        XCTAssertEqual(system.workspace.hiddenLog, [.init(pid: pid, hidden: true)])
        XCTAssertEqual(system.workspace.activateLog, [pid])
        assertThrows(.appNotRunning(42), try system.workspace.setHidden(pid: 42, true))
        assertThrows(.appNotRunning(42), try system.workspace.activate(pid: 42))
    }

    // MARK: Window system

    private func windowSystemWithTwoWindows() -> (FakeWindowSystem, LiveWindow, LiveWindow) {
        let windows = FakeWindowSystem()
        let one = windows.makeWindow(title: "One", frame: Rect(x: 0, y: 0, width: 400, height: 300))
        let two = windows.makeWindow(title: "Two", frame: Rect(x: 50, y: 50, width: 400, height: 300))
        windows.setWindows(pid: 7, [one, two])
        return (windows, one, two)
    }

    func testOperationLogRecordsCallsInOrderAndAppliesThem() throws {
        let (windows, one, two) = windowSystemWithTwoWindows()
        try windows.setPosition(one.ref, x: 10, y: 20)
        try windows.setSize(one.ref, width: 500, height: 400)
        try windows.setMinimized(two.ref, true)
        try windows.setFullScreen(two.ref, true)
        try windows.raise(two.ref)

        XCTAssertEqual(
            windows.operations,
            [
                .setPosition(one.ref, x: 10, y: 20),
                .setSize(one.ref, width: 500, height: 400),
                .setMinimized(two.ref, true),
                .setFullScreen(two.ref, true),
                .raise(two.ref),
            ]
        )
        XCTAssertEqual(try windows.frame(of: one.ref), Rect(x: 10, y: 20, width: 500, height: 400))
        let live = try windows.windows(of: 7)
        XCTAssertEqual(live.map(\.title), ["Two", "One"], "raise moves the window to the front of its app")
        XCTAssertEqual(live.first?.minimized, true)
        XCTAssertEqual(live.first?.fullScreen, true)
        windows.clearOperations()
        XCTAssertEqual(windows.operations, [])
    }

    func testInjectedFailureThrowsOnlyForThatRef() throws {
        let (windows, one, two) = windowSystemWithTwoWindows()
        windows.failOperations(on: one.ref, error: .operationFailed("nope"))

        assertThrows(.operationFailed("nope"), try windows.setPosition(one.ref, x: 1, y: 1))
        assertThrows(.operationFailed("nope"), try windows.raise(one.ref))
        XCTAssertNoThrow(try windows.setPosition(two.ref, x: 1, y: 1))
        XCTAssertEqual(try windows.frame(of: one.ref), one.frame, "the failed call changed nothing")
        XCTAssertEqual(try windows.frame(of: two.ref).x, 1)
        XCTAssertEqual(windows.operations.count, 3, "failed calls are still recorded")
    }

    func testInjectedFailureCanBeLimitedToNCalls() throws {
        let (windows, one, _) = windowSystemWithTwoWindows()
        windows.failOperations(on: one.ref, times: 2)
        XCTAssertThrowsError(try windows.setPosition(one.ref, x: 1, y: 1))
        XCTAssertThrowsError(try windows.setPosition(one.ref, x: 1, y: 1))
        XCTAssertNoThrow(try windows.setPosition(one.ref, x: 1, y: 1))
        XCTAssertEqual(try windows.frame(of: one.ref).x, 1)
    }

    func testMinimumSizeClampIsVisibleThroughFrame() throws {
        let (windows, one, two) = windowSystemWithTwoWindows()
        windows.minimumSizes[one.ref] = (width: 600, height: 450)
        try windows.setSize(one.ref, width: 300, height: 700)
        try windows.setSize(two.ref, width: 300, height: 200)
        let clamped = try windows.frame(of: one.ref)
        XCTAssertEqual(clamped.width, 600)
        XCTAssertEqual(clamped.height, 700)
        XCTAssertEqual(try windows.frame(of: two.ref).width, 300, "other windows are not clamped")
        XCTAssertEqual(
            windows.operations.first,
            .setSize(one.ref, width: 300, height: 700),
            "the log keeps the requested size"
        )
    }

    func testIgnoredPositionLeavesFrameUnchanged() throws {
        let (windows, one, _) = windowSystemWithTwoWindows()
        windows.ignoresPosition.insert(one.ref)
        try windows.setPosition(one.ref, x: 900, y: 900)
        XCTAssertEqual(try windows.frame(of: one.ref), one.frame)
        XCTAssertEqual(windows.operations, [.setPosition(one.ref, x: 900, y: 900)])
    }

    func testUnknownWindowIsGone() {
        let windows = FakeWindowSystem()
        let ghost = WindowRef(raw: 999)
        assertThrows(.windowGone(ghost), try windows.frame(of: ghost))
        assertThrows(.windowGone(ghost), try windows.setPosition(ghost, x: 0, y: 0))
    }

    func testFrontToBackFramesFollowsRaiseAndSkipsMinimized() throws {
        let (windows, one, two) = windowSystemWithTwoWindows()
        XCTAssertEqual(windows.frontToBackFrames().map(\.frame), [one.frame, two.frame])
        try windows.raise(two.ref)
        XCTAssertEqual(windows.frontToBackFrames().map(\.frame), [two.frame, one.frame])
        try windows.setMinimized(two.ref, true)
        XCTAssertEqual(windows.frontToBackFrames(), [ZOrderEntry(pid: 7, frame: one.frame)])
        windows.zOrderOverride = [ZOrderEntry(pid: 1, frame: frameA)]
        XCTAssertEqual(windows.frontToBackFrames(), [ZOrderEntry(pid: 1, frame: frameA)])
    }

    func testWindowListErrorIsPerPid() throws {
        let (windows, _, _) = windowSystemWithTwoWindows()
        windows.windowListErrors[7] = .permissionDenied
        assertThrows(.permissionDenied, try windows.windows(of: 7))
        XCTAssertEqual(try windows.windows(of: 8), [])
    }

    // MARK: Permissions, displays, services

    func testFakePermissions() {
        let permissions = FakePermissions(accessibility: false, automation: ["com.a": .denied])
        XCTAssertFalse(permissions.accessibilityTrusted())
        XCTAssertEqual(permissions.automationState(targetBundleId: "com.a"), .denied)
        XCTAssertEqual(permissions.automationState(targetBundleId: "com.other"), .granted)
        permissions.accessibility = true
        XCTAssertTrue(permissions.accessibilityTrusted())
    }

    func testFakeServicesShareOneSetOfFakes() throws {
        let layout = LayoutBuilder.twoDisplays().build()
        let system = FakeSystem(displays: layout.displays, launchDelaySleeps: 1)
        system.workspace.installed = [
            .init(
                name: "Notes",
                bundleId: "com.apple.Notes",
                path: "/Applications/Notes.app",
                windows: [system.windows.makeWindow(title: "Doc", frame: frameA)]
            )
        ]
        let services = SystemServices.fake(system)
        XCTAssertEqual(services.displays.currentDisplays(), layout.displays)
        XCTAssertTrue(services.permissions.accessibilityTrusted())

        let pid = try services.workspace.launch(AppLocation(path: "/Applications/Notes.app"))
        XCTAssertEqual(try services.windows.windows(of: pid), [])
        services.clock.sleep(1)
        XCTAssertEqual(try services.windows.windows(of: pid).count, 1)
        XCTAssertEqual(system.clock.sleepCount, 1)
    }

    func testFakeConvenienceInitializerWiresClockToWindowSystem() throws {
        let clock = FakeClock()
        let windows = FakeWindowSystem(clock: clock)
        let template = windows.makeWindow(title: "W", frame: frameA)
        let workspace = FakeWorkspace(
            windows: windows,
            installed: [.init(name: "A", bundleId: "com.a", path: "/A.app", windows: [template])],
            launchDelaySleeps: 2
        )
        let services = SystemServices.fake(workspace: workspace, windows: windows, clock: clock)
        let pid = try services.workspace.launch(AppLocation(path: "/A.app"))
        services.clock.sleep(1)
        XCTAssertEqual(try services.windows.windows(of: pid), [])
        services.clock.sleep(1)
        XCTAssertEqual(try services.windows.windows(of: pid).count, 1)
        // The default call builds a complete, working set.
        XCTAssertEqual(SystemServices.fake().displays.currentDisplays(), [])
    }

    // MARK: LayoutBuilder

    func testLayoutBuilderProducesAValidRoundTrippingLayout() throws {
        let layout = LayoutBuilder.twoDisplays()
            .app(
                "Safari",
                bundleId: "com.apple.Safari",
                windows: [
                    LayoutBuilder.window("Apple", x: 100, y: 100, width: 800, height: 600, order: 0),
                    LayoutBuilder.window(
                        "Side",
                        x: 1600,
                        y: -100,
                        width: 700,
                        height: 500,
                        displayId: LayoutBuilder.sideDisplayId,
                        displayOrigin: (1512, -200),
                        order: 1
                    ),
                ]
            )
            .app("Notes", hidden: true)
            .build()

        XCTAssertEqual(layout.displays.map(\.id), [LayoutBuilder.mainDisplayId, LayoutBuilder.sideDisplayId])
        XCTAssertEqual(layout.displays.filter(\.isMain).count, 1)
        XCTAssertEqual(layout.apps[1].bundlePath, "/Applications/Notes.app", "an app without ids gets a path")
        XCTAssertEqual(layout.apps[0].windows[1].relativeFrame, Rect(x: 88, y: 100, width: 700, height: 500))

        let data = try LayoutBuilder.twoDisplays()
            .app("Safari", bundleId: "com.apple.Safari", windows: layout.apps[0].windows)
            .encoded()
        let decoded = try LayoutCodec.decode(data, name: "built")
        XCTAssertEqual(decoded.apps[0].windows, layout.apps[0].windows)
        XCTAssertEqual(try LayoutCodec.encode(decoded), data, "encoding is byte-stable")
        XCTAssertNoThrow(try LayoutCodec.decode(try LayoutCodec.encode(layout), name: "full"))
    }

    func testSingleDisplayPreset() {
        let layout = LayoutBuilder.singleDisplay().build()
        XCTAssertEqual(layout.displays.count, 1)
        XCTAssertTrue(layout.displays[0].isMain)
        XCTAssertEqual(layout.schemaVersion, MacSpaceVersion.schemaVersion)
        XCTAssertEqual(layout.capturedAt, LayoutBuilder.defaultCapturedAt)
    }
}
