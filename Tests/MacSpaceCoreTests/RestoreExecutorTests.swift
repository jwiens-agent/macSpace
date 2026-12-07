import MacSpaceCore
import MacSpaceTestSupport
import XCTest

final class RestoreExecutorTests: XCTestCase {
    // MARK: Helpers

    private typealias B = LayoutBuilder

    private let target = Rect(x: 100, y: 100, width: 800, height: 600)
    private let initialFrame = Rect(x: 5, y: 5, width: 50, height: 50)

    private func win(
        _ title: String, x: Double = 100, y: Double = 100, w: Double = 800, h: Double = 600,
        minimized: Bool = false, fullScreen: Bool = false, order: Int = 0
    ) -> WindowEntry {
        B.window(
            title, x: x, y: y, width: w, height: h, minimized: minimized, fullScreen: fullScreen, order: order)
    }

    private func makeSystem(_ layout: Layout) -> FakeSystem {
        FakeSystem(displays: layout.displays)
    }

    /// Starts an app that is already running with the given live windows.
    @discardableResult
    private func start(
        _ sys: FakeSystem, _ name: String, pid: Int32, id: String? = nil, hidden: Bool = false,
        windows: [LiveWindow] = []
    ) -> [LiveWindow] {
        sys.workspace.apps.append(
            RunningApp(
                pid: pid, name: name, bundleId: id ?? "test.\(name)", bundlePath: "/Applications/\(name).app",
                hidden: hidden, isRegular: true))
        sys.windows.setWindows(pid: pid, windows)
        return windows
    }

    private func live(_ sys: FakeSystem, _ title: String, minimized: Bool = false, fullScreen: Bool = false)
        -> LiveWindow
    {
        sys.windows.makeWindow(title: title, frame: initialFrame, minimized: minimized, fullScreen: fullScreen)
    }

    private func install(_ sys: FakeSystem, _ name: String, windows: [LiveWindow] = []) {
        sys.workspace.installed.append(
            FakeWorkspace.InstalledApp(
                name: name, bundleId: "test.\(name)", path: "/Applications/\(name).app", windows: windows))
    }

    private func plan(_ layout: Layout, _ sys: FakeSystem) -> RestorePlan {
        var live: [Int32: [LiveWindow]] = [:]
        for app in sys.workspace.apps { live[app.pid] = (try? sys.windows.windows(of: app.pid)) ?? [] }
        return RestorePlanner.plan(
            layout: layout, displays: sys.displays.displays, running: sys.workspace.apps, liveWindows: live,
            locate: { sys.workspace.locateApp(bundleId: $0, bundlePath: $1) })
    }

    private func positionCalls(_ sys: FakeSystem) -> Int {
        sys.windows.operations.filter {
            switch $0 {
            case .setPosition: return true
            default: return false
            }
        }.count
    }

    private func sizeCalls(_ sys: FakeSystem) -> Int {
        sys.windows.operations.filter {
            switch $0 {
            case .setSize: return true
            default: return false
            }
        }.count
    }

    private func frame(_ sys: FakeSystem, _ window: LiveWindow) throws -> Rect {
        try sys.windows.frame(of: window.ref)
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

    private func kind(_ action: PlannedAction) -> String {
        switch action {
        case .launch: return "launch"
        case .unhide: return "unhide"
        case .exitFullScreen: return "exitFullScreen"
        case .unminimize: return "unminimize"
        case .place: return "place"
        case .minimize: return "minimize"
        case .enterFullScreen: return "enterFullScreen"
        case .raise: return "raise"
        case .hide: return "hide"
        }
    }

    private func expectedHiddenCalls(_ actions: [PlannedAction]) -> [FakeWorkspace.HiddenCall] {
        actions.compactMap { action -> FakeWorkspace.HiddenCall? in
            switch action {
            case .hide(let app): return app.pid.map { FakeWorkspace.HiddenCall(pid: $0, hidden: true) }
            case .unhide(let app): return app.pid.map { FakeWorkspace.HiddenCall(pid: $0, hidden: false) }
            default: return nil
            }
        }
    }

    // MARK: AC1 operation log maps 1:1 onto the plan (SPEC AC6)

    func testOperationLogMapsOneToOneOntoPlanActions() throws {
        let layout = B.singleDisplay()
            .app(
                "Safari", bundleId: "test.Safari",
                windows: [
                    win("A", order: 0),
                    win("B", x: 200, y: 150, w: 700, h: 500, minimized: true, order: 1),
                ]
            )
            .app(
                "Notes", bundleId: "test.Notes", hidden: true,
                windows: [win("N", x: 0, y: 37, w: 1512, h: 945, fullScreen: true, order: 2)]
            )
            .app("Mail", bundleId: "test.Mail", windows: [win("M", x: 50, y: 60, w: 640, h: 480, order: 3)])
            .build()
        let sys = makeSystem(layout)
        start(sys, "Safari", pid: 10, windows: [live(sys, "A"), live(sys, "B", minimized: true)])
        start(sys, "Notes", pid: 11, windows: [live(sys, "N", fullScreen: true)])
        start(sys, "Mail", pid: 12, hidden: true, windows: [live(sys, "M")])
        let other = start(sys, "Other", pid: 13, windows: [live(sys, "O")])

        let expected = plan(layout, sys)
        let result = RestoreExecutor(services: sys.services).run(layout: layout, timeout: 5)

        XCTAssertEqual(result.plan, expected)
        // Every kind of action is in this plan, so the mapping below covers all of them.
        let kinds = Set(expected.actions.map { kind($0) })
        XCTAssertEqual(
            kinds, ["unhide", "exitFullScreen", "unminimize", "place", "minimize", "enterFullScreen", "raise", "hide"])
        XCTAssertEqual(sys.windows.operations, expectedOperations(expected.actions))
        XCTAssertEqual(sys.workspace.hiddenLog, expectedHiddenCalls(expected.actions))
        XCTAssertTrue(sys.workspace.launchLog.isEmpty)
        XCTAssertEqual(sys.clock.sleepCount, 0)
        // An app that is not in the layout gets nothing.
        XCTAssertFalse(sys.windows.operations.contains { $0.window == other[0].ref })
        XCTAssertFalse(sys.workspace.hiddenLog.contains { $0.pid == 13 })
        XCTAssertEqual(result.report.placed, 4)
        XCTAssertEqual(result.report.total, 4)
        XCTAssertEqual(result.report.exitCode, 0)
    }

    // MARK: AC2 launch, wait, re-plan, place

    func testLaunchWaitsForWindowsThenPlacesThemAtTheTargets() throws {
        let layout = B.singleDisplay()
            .app(
                "Notes", bundleId: "test.Notes",
                windows: [win("One", order: 0), win("Two", x: 300, y: 200, w: 640, h: 480, order: 1)]
            ).build()
        let sys = FakeSystem(displays: layout.displays, launchDelaySleeps: 3)
        install(sys, "Notes", windows: [live(sys, "One"), live(sys, "Two")])

        let result = RestoreExecutor(services: sys.services).run(layout: layout, timeout: 10)

        XCTAssertEqual(sys.workspace.launchLog, [AppLocation(path: "/Applications/Notes.app")])
        XCTAssertEqual(sys.clock.sleepCount, 3)
        XCTAssertEqual(sys.clock.sleeps, [0.25, 0.25, 0.25])
        XCTAssertEqual(result.plan.apps[0].status, .running(pid: 1000))
        let windows = try sys.windows.windows(of: 1000)
        XCTAssertEqual(windows.count, 2)
        let one = try XCTUnwrap(windows.first { $0.title == "One" })
        let two = try XCTUnwrap(windows.first { $0.title == "Two" })
        XCTAssertEqual(one.frame, target)
        XCTAssertEqual(two.frame, Rect(x: 300, y: 200, width: 640, height: 480))
        XCTAssertEqual(result.report.placed, 2)
        XCTAssertEqual(result.report.exitCode, 0)
        // The operations are those of the plan made after the launch.
        XCTAssertEqual(sys.windows.operations, expectedOperations(result.plan.actions))
    }

    func testLaunchedAppWithNoSavedWindowsIsNotWaitedFor() {
        let layout = B.singleDisplay().app("Notes", bundleId: "test.Notes").build()
        let sys = FakeSystem(displays: layout.displays, launchDelaySleeps: 3)
        install(sys, "Notes")
        let result = RestoreExecutor(services: sys.services).run(layout: layout, timeout: 10)
        XCTAssertEqual(sys.workspace.launchLog.count, 1)
        XCTAssertEqual(sys.clock.sleepCount, 0)
        XCTAssertEqual(result.report.exitCode, 0)
    }

    // MARK: AC3 timeout

    func testWindowsThatNeverAppearStopAtTheDeadlineAndAreUnmatched() {
        let layout = B.singleDisplay()
            .app("Notes", bundleId: "test.Notes", windows: [win("One", order: 0), win("Two", order: 1)]).build()
        let sys = FakeSystem(displays: layout.displays, launchDelaySleeps: 1000)
        install(sys, "Notes", windows: [live(sys, "One"), live(sys, "Two")])

        let result = RestoreExecutor(services: sys.services).run(layout: layout, timeout: 1)

        XCTAssertEqual(sys.clock.sleepCount, 4)
        XCTAssertEqual(sys.clock.time, 1.0)
        XCTAssertTrue(sys.windows.operations.isEmpty)
        XCTAssertEqual(result.report.placed, 0)
        XCTAssertEqual(result.report.total, 2)
        XCTAssertEqual(
            result.report.unmatched.map { "\($0.app)/\($0.title ?? "-")" }, ["Notes/One", "Notes/Two"])
        XCTAssertTrue(result.report.appsNotFound.isEmpty)
        XCTAssertEqual(result.report.exitCode, 4)
    }

    func testDeadlineIsOneOverallDeadlineAndLastSleepIsShortened() {
        let layout = B.singleDisplay()
            .app("Notes", bundleId: "test.Notes", windows: [win("One")])
            .app("Mail", bundleId: "test.Mail", windows: [win("Two")]).build()
        let sys = FakeSystem(displays: layout.displays, launchDelaySleeps: 1000)
        install(sys, "Notes", windows: [live(sys, "One")])
        install(sys, "Mail", windows: [live(sys, "Two")])
        let result = RestoreExecutor(services: sys.services).run(layout: layout, timeout: 0.625)
        XCTAssertEqual(sys.clock.sleeps, [0.25, 0.25, 0.125])
        XCTAssertEqual(sys.workspace.launchLog.count, 2)
        XCTAssertEqual(result.report.unmatched.count, 2)
        XCTAssertEqual(result.report.exitCode, 4)
    }

    func testPartlyAppearedWindowsPlaceWhatIsThereAndReportTheRest() throws {
        let layout = B.singleDisplay()
            .app("Notes", bundleId: "test.Notes", windows: [win("One", order: 0), win("Two", order: 1)]).build()
        let sys = FakeSystem(displays: layout.displays)
        install(sys, "Notes", windows: [live(sys, "One")])
        let result = RestoreExecutor(services: sys.services).run(layout: layout, timeout: 0.5)
        XCTAssertEqual(sys.clock.sleepCount, 2)
        XCTAssertEqual(result.report.placed, 1)
        XCTAssertEqual(result.report.unmatched.map(\.title), ["Two"])
        XCTAssertEqual(result.report.exitCode, 4)
    }

    // MARK: AC4 retry and size warnings

    func testIgnoredPositionIsRetriedExactlyOnceThenReportedNotPlaced() throws {
        let layout = B.singleDisplay().app("Mail", bundleId: "test.Mail", windows: [win("M")]).build()
        let sys = makeSystem(layout)
        let m = live(sys, "M")
        start(sys, "Mail", pid: 5, windows: [m])
        sys.windows.ignoresPosition.insert(m.ref)

        let result = RestoreExecutor(services: sys.services).run(layout: layout, timeout: 5)

        XCTAssertEqual(positionCalls(sys), 4)
        XCTAssertEqual(sizeCalls(sys), 2)
        XCTAssertEqual(result.report.placed, 0)
        XCTAssertEqual(result.report.notPlaced.count, 1)
        XCTAssertEqual(
            result.report.notPlaced[0].detail, "position ignored (wanted 100,100 800x600, found 5,5 800x600)")
        XCTAssertEqual(result.report.exitCode, 4)
    }

    func testSizeClampedByTheAppIsAWarningWithExitZero() throws {
        let layout = B.singleDisplay().app("Mail", bundleId: "test.Mail", windows: [win("M")]).build()
        let sys = makeSystem(layout)
        let m = live(sys, "M")
        start(sys, "Mail", pid: 5, windows: [m])
        sys.windows.minimumSizes[m.ref] = (width: 900, height: 700)

        let result = RestoreExecutor(services: sys.services).run(layout: layout, timeout: 5)

        XCTAssertEqual(result.report.placed, 1)
        XCTAssertTrue(result.report.notPlaced.isEmpty)
        XCTAssertEqual(result.report.warnings, ["Mail \"M\": size is 900x700, wanted 800x600"])
        XCTAssertEqual(result.report.exitCode, 0)
        XCTAssertEqual(sizeCalls(sys), 1, "no retry for a size difference")
    }

    // MARK: AC5 one failure does not stop the others

    func testFailureOnOneWindowDoesNotStopTheOthers() throws {
        let layout = B.singleDisplay()
            .app(
                "Mail", bundleId: "test.Mail",
                windows: [win("Bad", order: 0), win("Good", x: 300, y: 300, order: 1)]
            ).build()
        let sys = makeSystem(layout)
        let bad = live(sys, "Bad")
        let good = live(sys, "Good")
        start(sys, "Mail", pid: 5, windows: [bad, good])
        sys.windows.failOperations(on: bad.ref, error: .operationFailed("injected"))

        let result = RestoreExecutor(services: sys.services).run(layout: layout, timeout: 5)

        XCTAssertEqual(try frame(sys, good), Rect(x: 300, y: 300, width: 800, height: 600))
        XCTAssertEqual(result.report.placed, 1)
        XCTAssertEqual(result.report.notPlaced.map(\.title), ["Bad"])
        XCTAssertEqual(result.report.notPlaced[0].detail, "injected")
        XCTAssertEqual(result.report.failures.map(\.detail), ["raise failed: injected"])
        XCTAssertEqual(result.report.exitCode, 4)
        XCTAssertTrue(result.report.permissionProblems.isEmpty)
        XCTAssertTrue(sys.windows.operations.contains(.raise(good.ref)))
    }

    func testPermissionDeniedIsListedAsAPermissionProblem() throws {
        let layout = B.singleDisplay().app("Mail", bundleId: "test.Mail", windows: [win("M")]).build()
        let sys = makeSystem(layout)
        let m = live(sys, "M")
        start(sys, "Mail", pid: 5, windows: [m])
        sys.windows.failOperations(on: m.ref, error: .permissionDenied)

        let result = RestoreExecutor(services: sys.services).run(layout: layout, timeout: 5)

        XCTAssertEqual(
            result.report.permissionProblems,
            [
                "place Mail \"M\": permission denied (check Accessibility)",
                "raise Mail \"M\": permission denied (check Accessibility)",
            ])
        XCTAssertEqual(result.report.exitCode, 4)
    }

    // MARK: AC6 apps not found and launch failures

    func testAppNotFoundAndLaunchFailureAreReportedAndOthersGoOn() throws {
        let layout = B.singleDisplay()
            .app("Ghost", bundleId: "test.Ghost", windows: [win("G")])
            .app("Broken", bundleId: "test.Broken", windows: [win("B")])
            .app("Mail", bundleId: "test.Mail", windows: [win("M")]).build()
        let sys = makeSystem(layout)
        install(sys, "Broken", windows: [live(sys, "B")])
        sys.workspace.launchFailures["/Applications/Broken.app"] = .launchFailed("boom")
        let m = live(sys, "M")
        start(sys, "Mail", pid: 5, windows: [m])
        let other = start(sys, "Other", pid: 6, windows: [live(sys, "O")])

        let result = RestoreExecutor(services: sys.services).run(layout: layout, timeout: 5)

        XCTAssertEqual(
            result.report.appsNotFound,
            [
                RestoreIssue(app: "Ghost", detail: "not installed"),
                RestoreIssue(app: "Broken", detail: "launch failed: boom"),
            ])
        XCTAssertEqual(sys.workspace.launchLog, [AppLocation(path: "/Applications/Broken.app")])
        XCTAssertEqual(sys.clock.sleepCount, 0, "nothing was launched, so nothing is waited for")
        XCTAssertTrue(result.report.unmatched.isEmpty)
        XCTAssertEqual(result.report.placed, 1)
        XCTAssertEqual(result.report.total, 3)
        XCTAssertEqual(try frame(sys, m), target)
        XCTAssertEqual(result.report.exitCode, 4)
        XCTAssertFalse(sys.windows.operations.contains { $0.window == other[0].ref })
        XCTAssertTrue(sys.workspace.hiddenLog.isEmpty)
    }

    func testFailedLaunchDoesNotStopOtherLaunches() throws {
        let layout = B.singleDisplay()
            .app("Broken", bundleId: "test.Broken", windows: [win("B")])
            .app("Notes", bundleId: "test.Notes", windows: [win("N")]).build()
        let sys = FakeSystem(displays: layout.displays, launchDelaySleeps: 2)
        install(sys, "Broken", windows: [live(sys, "B")])
        install(sys, "Notes", windows: [live(sys, "N")])
        sys.workspace.launchFailures["/Applications/Broken.app"] = .launchFailed("boom")

        let result = RestoreExecutor(services: sys.services).run(layout: layout, timeout: 10)

        XCTAssertEqual(sys.workspace.launchLog.count, 2)
        XCTAssertEqual(sys.clock.sleepCount, 2)
        XCTAssertEqual(result.report.placed, 1)
        XCTAssertEqual(result.report.appsNotFound.map(\.app), ["Broken"])
        XCTAssertEqual(result.report.exitCode, 4)
        // The re-plan did not try to launch the broken app again.
        XCTAssertEqual(sys.workspace.launchLog.filter { $0.path == "/Applications/Broken.app" }.count, 1)
    }

    // MARK: AC7 hide, unhide, minimize and full screen

    func testHiddenAppThatMustBeLaunchedEndsHiddenThroughItsLaunchedPid() throws {
        let layout = B.singleDisplay()
            .app("Notes", bundleId: "test.Notes", hidden: true, windows: [win("N")]).build()
        let sys = FakeSystem(displays: layout.displays, launchDelaySleeps: 2)
        install(sys, "Notes", windows: [live(sys, "N")])
        // A running app with the same display name but another identity must never be touched.
        start(sys, "Notes", pid: 50, id: "other.notes")

        let first = plan(layout, sys)
        XCTAssertEqual(first.actions.last, .hide(AppTarget(name: "Notes", pid: nil)), "a preview entry only")

        let result = RestoreExecutor(services: sys.services).run(layout: layout, timeout: 10)

        XCTAssertEqual(sys.workspace.hiddenLog, [FakeWorkspace.HiddenCall(pid: 1000, hidden: true)])
        XCTAssertEqual(result.plan.actions.last, .hide(AppTarget(name: "Notes", pid: 1000)))
        let launched = try XCTUnwrap(sys.workspace.apps.first { $0.pid == 1000 })
        XCTAssertTrue(launched.hidden)
        let decoy = try XCTUnwrap(sys.workspace.apps.first { $0.pid == 50 })
        XCTAssertFalse(decoy.hidden)
        XCTAssertEqual(result.report.placed, 1)
        XCTAssertEqual(result.report.exitCode, 0)
    }

    func testHideOfAnAppThatNeverShowsUpIsSkippedNotResolvedByName() {
        let layout = B.singleDisplay()
            .app("Notes", bundleId: "test.Notes", hidden: true, windows: [win("N")]).build()
        let sys = FakeSystem(displays: layout.displays, launchDelaySleeps: 1000)
        install(sys, "Notes", windows: [live(sys, "N")])
        sys.workspace.launchFailures["/Applications/Notes.app"] = .launchFailed("boom")
        start(sys, "Notes", pid: 50, id: "other.notes")

        let result = RestoreExecutor(services: sys.services).run(layout: layout, timeout: 1)

        XCTAssertTrue(sys.workspace.hiddenLog.isEmpty)
        XCTAssertEqual(result.report.exitCode, 4)
    }

    func testUnhideMinimizeAndFullScreenTransitionsAreApplied() throws {
        let layout = B.singleDisplay()
            .app(
                "Mail", bundleId: "test.Mail",
                windows: [
                    win("Min", minimized: true, order: 0),
                    win("Full", x: 0, y: 37, w: 1512, h: 945, fullScreen: true, order: 1),
                    win("Leave", x: 10, y: 50, w: 400, h: 300, order: 2),
                    win("Open", x: 20, y: 60, w: 400, h: 300, order: 3),
                ]
            ).build()
        let sys = makeSystem(layout)
        let minW = live(sys, "Min")
        let fullW = live(sys, "Full")
        let leaveW = live(sys, "Leave", fullScreen: true)
        let openW = live(sys, "Open", minimized: true)
        start(sys, "Mail", pid: 5, hidden: true, windows: [minW, fullW, leaveW, openW])

        let result = RestoreExecutor(services: sys.services).run(layout: layout, timeout: 5)

        XCTAssertEqual(sys.workspace.hiddenLog, [FakeWorkspace.HiddenCall(pid: 5, hidden: false)])
        let now = try sys.windows.windows(of: 5)
        func state(_ w: LiveWindow) -> LiveWindow { now.first { $0.ref == w.ref }! }
        XCTAssertTrue(state(minW).minimized)
        XCTAssertFalse(state(minW).fullScreen)
        XCTAssertTrue(state(fullW).fullScreen)
        XCTAssertFalse(state(leaveW).fullScreen)
        XCTAssertFalse(state(openW).minimized)
        let ops = sys.windows.operations
        func index(_ op: WindowOp) -> Int { ops.firstIndex(of: op)! }
        // Leave full screen before placing; place before minimize and before entering full screen.
        XCTAssertLessThan(index(.setFullScreen(leaveW.ref, false)), index(.setPosition(leaveW.ref, x: 10, y: 50)))
        XCTAssertLessThan(index(.setMinimized(openW.ref, false)), index(.setPosition(openW.ref, x: 20, y: 60)))
        XCTAssertLessThan(index(.setPosition(minW.ref, x: 100, y: 100)), index(.setMinimized(minW.ref, true)))
        XCTAssertLessThan(index(.setPosition(fullW.ref, x: 0, y: 37)), index(.setFullScreen(fullW.ref, true)))
        XCTAssertFalse(ops.contains(.raise(minW.ref)), "minimized windows are not raised")
        XCTAssertFalse(ops.contains(.raise(fullW.ref)), "full-screen windows are not raised")
        XCTAssertEqual(result.report.exitCode, 0)
        XCTAssertEqual(ops, expectedOperations(result.plan.actions))
    }

    func testFullScreenTransitionIsPolledUntilItShowsUp() throws {
        let layout = B.singleDisplay()
            .app("Mail", bundleId: "test.Mail", windows: [win("M", x: 0, y: 37, w: 1512, h: 945, fullScreen: true)])
            .build()
        let sys = makeSystem(layout)
        let m = live(sys, "M")
        start(sys, "Mail", pid: 5, windows: [m])
        let slow = SlowFullScreen(sys.windows, hiddenPolls: 3)

        let result = RestoreExecutor(services: slow.services(sys)).run(layout: layout, timeout: 5)

        XCTAssertEqual(sys.clock.sleepCount, 3)
        XCTAssertEqual(result.report.exitCode, 0)
    }

    func testFullScreenThatNeverShowsUpFailsAfterTwoSeconds() throws {
        let layout = B.singleDisplay()
            .app("Mail", bundleId: "test.Mail", windows: [win("M", x: 0, y: 37, w: 1512, h: 945, fullScreen: true)])
            .build()
        let sys = makeSystem(layout)
        start(sys, "Mail", pid: 5, windows: [live(sys, "M")])
        let slow = SlowFullScreen(sys.windows, hiddenPolls: Int.max)

        let result = RestoreExecutor(services: slow.services(sys)).run(layout: layout, timeout: 5)

        XCTAssertEqual(sys.clock.time, 2.0)
        XCTAssertEqual(sys.clock.sleepCount, 8)
        XCTAssertEqual(result.report.failures.map(\.detail), ["enter full screen did not take effect within 2 seconds"])
        XCTAssertEqual(result.report.exitCode, 4)
    }

    // MARK: Window-list read errors

    func testReadErrorOnRunningAppIsAFailureNamingTheError() throws {  // (a)
        let layout = B.singleDisplay().app("Mail", bundleId: "test.Mail", windows: [win("M")]).build()
        let sys = makeSystem(layout)
        start(sys, "Mail", pid: 5, windows: [live(sys, "M")])
        sys.windows.windowListErrors[5] = .operationFailed("cannot complete")

        let result = RestoreExecutor(services: sys.services).run(layout: layout, timeout: 5)

        let expected = RestoreIssue(app: "Mail", detail: "could not read windows: cannot complete")
        XCTAssertEqual(result.report.failures, [expected])
        XCTAssertTrue(result.report.permissionProblems.isEmpty)
        XCTAssertEqual(result.report.exitCode, 4)
    }

    func testPermissionDeniedReadIsAlsoAPermissionProblem() throws {  // (b)
        let layout = B.singleDisplay().app("Mail", bundleId: "test.Mail", windows: [win("M")]).build()
        let sys = makeSystem(layout)
        start(sys, "Mail", pid: 5, windows: [live(sys, "M")])
        sys.windows.windowListErrors[5] = .permissionDenied

        let result = RestoreExecutor(services: sys.services).run(layout: layout, timeout: 5)

        let expected = RestoreIssue(app: "Mail", detail: "could not read windows: permission denied")
        XCTAssertEqual(result.report.failures, [expected])
        XCTAssertEqual(
            result.report.permissionProblems, ["list windows of Mail: permission denied (check Accessibility)"])
        XCTAssertEqual(result.report.exitCode, 4)
    }

    func testReadErrorBeforeLaunchThatClearsAfterReplanLeavesNoIssue() throws {  // (c)
        let layout = B.singleDisplay()
            .app("Mail", bundleId: "test.Mail", windows: [win("M")])
            .app("Notes", bundleId: "test.Notes", windows: [win("N")])
            .build()
        let sys = FakeSystem(displays: layout.displays, launchDelaySleeps: 1)
        start(sys, "Mail", pid: 5, windows: [live(sys, "M")])
        install(sys, "Notes", windows: [live(sys, "N")])
        sys.windows.windowListErrors[5] = .operationFailed("busy")
        // The error is gone once time has passed (the launch wait sleeps), so the second read works.
        sys.clock.onSleep.append { sys.windows.windowListErrors = [:] }

        let result = RestoreExecutor(services: sys.services).run(layout: layout, timeout: 5)

        XCTAssertGreaterThan(sys.clock.sleepCount, 0)
        XCTAssertTrue(result.report.failures.isEmpty)
        XCTAssertTrue(result.report.unmatched.isEmpty)
        XCTAssertEqual(result.report.placed, 2)
        XCTAssertEqual(result.report.exitCode, 0)
    }

    func testFullScreenVerificationReadErrorIsNamedAndListedAsPermissionProblem() throws {  // (d)
        let layout = B.singleDisplay()
            .app("Mail", bundleId: "test.Mail", windows: [win("M", x: 0, y: 37, w: 1512, h: 945, fullScreen: true)])
            .build()
        let sys = makeSystem(layout)
        start(sys, "Mail", pid: 5, windows: [live(sys, "M")])
        let wrapped = SlowFullScreen(sys.windows, hiddenPolls: 0)
        wrapped.failReadsAfterFullScreenWrite = .permissionDenied

        let result = RestoreExecutor(services: wrapped.services(sys)).run(layout: layout, timeout: 5)

        XCTAssertEqual(sys.clock.time, 2.0, "keeps polling until the deadline")
        XCTAssertEqual(sys.clock.sleepCount, 8)
        XCTAssertEqual(
            result.report.failures,
            [
                RestoreIssue(
                    app: "Mail", title: "M",
                    detail: "enter full screen not confirmed: could not read windows: permission denied")
            ])
        XCTAssertEqual(
            result.report.permissionProblems,
            ["read windows for enter full screen Mail \"M\": permission denied (check Accessibility)"])
        XCTAssertEqual(result.report.exitCode, 4)
    }

    // MARK: Display mapping and extra windows

    func testWindowsOfAMissingDisplayAreMovedOntoTheConnectedOne() throws {
        let layout = B.twoDisplays()
            .app(
                "Mail", bundleId: "test.Mail",
                windows: [
                    B.window(
                        "M", x: 1512 + 256, y: -200 + 144, width: 512, height: 288, displayId: B.sideDisplayId,
                        displayOrigin: (1512, -200))
                ]
            ).build()
        let sys = FakeSystem(displays: [layout.displays[0]])
        let m = live(sys, "M")
        start(sys, "Mail", pid: 5, windows: [m])
        let expected = plan(layout, sys)
        let result = RestoreExecutor(services: sys.services).run(layout: layout, timeout: 5)
        XCTAssertEqual(result.report.exitCode, 0)
        let wanted = expected.actions.compactMap { action -> Rect? in
            if case .place(_, let frame) = action { return frame }
            return nil
        }
        XCTAssertEqual(wanted.count, 1)
        XCTAssertEqual(try frame(sys, m), wanted[0])
        XCTAssertEqual(layout.displays[0].visibleFrame.intersection(wanted[0]), wanted[0], "fully on screen")
    }

    func testExtraLiveWindowsAreNeverTouched() throws {
        let layout = B.singleDisplay().app("Mail", bundleId: "test.Mail", windows: [win("M")]).build()
        let sys = makeSystem(layout)
        let m = live(sys, "M")
        let extra = live(sys, "Extra")
        start(sys, "Mail", pid: 5, windows: [m, extra])
        _ = RestoreExecutor(services: sys.services).run(layout: layout, timeout: 5)
        XCTAssertFalse(sys.windows.operations.contains { $0.window == extra.ref })
        XCTAssertEqual(try frame(sys, extra), initialFrame)
    }

    // MARK: AC8 report text

    func testReportGolden() {
        let report = RestoreReport(
            placed: 3,
            total: 8,
            unmatched: [
                RestoreIssue(app: "Safari", title: "Docs", detail: "no matching window"),
                RestoreIssue(app: "Notes", title: "", detail: "no matching window"),
            ],
            notPlaced: [
                RestoreIssue(
                    app: "Terminal", title: "build",
                    detail: "position ignored (wanted 100,100 800x600, found 5,5 800x600)")
            ],
            failures: [RestoreIssue(app: "Mail", title: "Inbox", detail: "minimize failed: the window is gone")],
            appsNotFound: [
                RestoreIssue(app: "Ghost", detail: "not installed"),
                RestoreIssue(app: "Broken", detail: "launch failed: boom"),
            ],
            permissionProblems: ["place Terminal \"build\": permission denied (check Accessibility)"],
            warnings: ["Safari \"Apple\": size is 700x500, wanted 800x600"]
        )
        let expected = """
            Restore summary
              Windows placed: 3 of 8
              Windows not matched (2):
                Safari "Docs"
                Notes (untitled)
              Windows not placed (1):
                Terminal "build": position ignored (wanted 100,100 800x600, found 5,5 800x600)
              Failed operations (1):
                Mail "Inbox": minimize failed: the window is gone
              Apps not found (2):
                Ghost: not installed
                Broken: launch failed: boom
              Permission problems (1):
                place Terminal "build": permission denied (check Accessibility)
              Warnings (1):
                Safari "Apple": size is 700x500, wanted 800x600
            Result: incomplete (exit code 4)

            """
        XCTAssertEqual(report.render(), expected)
        XCTAssertEqual(report.exitCode, 4)
    }

    func testCleanReportGoldenAndWarningsDoNotChangeTheExitCode() {
        XCTAssertEqual(
            RestoreReport(placed: 2, total: 2).render(),
            "Restore summary\n  Windows placed: 2 of 2\nResult: complete\n")
        let warned = RestoreReport(placed: 1, total: 1, warnings: ["Mail \"M\": size is 1x1, wanted 2x2"])
        XCTAssertEqual(warned.exitCode, 0)
        XCTAssertEqual(
            warned.render(),
            "Restore summary\n  Windows placed: 1 of 1\n  Warnings (1):\n    Mail \"M\": size is 1x1, wanted 2x2\n"
                + "Result: complete\n")
    }

    func testEachKindOfProblemAloneGivesExitCodeFour() {
        let issue = RestoreIssue(app: "A", detail: "x")
        XCTAssertEqual(RestoreReport(unmatched: [issue]).exitCode, 4)
        XCTAssertEqual(RestoreReport(notPlaced: [issue]).exitCode, 4)
        XCTAssertEqual(RestoreReport(failures: [issue]).exitCode, 4)
        XCTAssertEqual(RestoreReport(appsNotFound: [issue]).exitCode, 4)
        XCTAssertEqual(RestoreReport(permissionProblems: ["p"]).exitCode, 4)
        XCTAssertEqual(RestoreReport().exitCode, 0)
    }

    func testRealRunReportRendersEndToEnd() {
        let layout = B.singleDisplay()
            .app("Ghost", bundleId: "test.Ghost", windows: [win("G")])
            .app("Mail", bundleId: "test.Mail", windows: [win("M")]).build()
        let sys = makeSystem(layout)
        start(sys, "Mail", pid: 5, windows: [live(sys, "M")])
        let result = RestoreExecutor(services: sys.services).run(layout: layout, timeout: 5)
        XCTAssertEqual(
            result.report.render(),
            """
            Restore summary
              Windows placed: 1 of 2
              Apps not found (1):
                Ghost: not installed
            Result: incomplete (exit code 4)

            """)
    }
}

// `WindowRef` is also a Carbon type name, so the module-qualified type is named once here.
private typealias SysWindowRef = MacSpaceCore.WindowRef

/// Wraps a `FakeWindowSystem` so that a full-screen change shows up in `windows(of:)` only after `hiddenPolls`
/// reads, as a real animation does.
private final class SlowFullScreen: WindowSystem {
    private let inner: FakeWindowSystem
    private let hiddenPolls: Int
    private var pending: [SysWindowRef: (value: Bool, left: Int)] = [:]

    init(_ inner: FakeWindowSystem, hiddenPolls: Int) {
        self.inner = inner
        self.hiddenPolls = hiddenPolls
    }

    func services(_ sys: FakeSystem) -> SystemServices {
        SystemServices(
            displays: sys.displays, workspace: sys.workspace, windows: self, permissions: sys.permissions,
            clock: sys.clock)
    }

    /// When set, every read after a full-screen write throws this.
    var failReadsAfterFullScreenWrite: SystemError?
    private var fullScreenWritten = false

    func windows(of pid: Int32) throws -> [LiveWindow] {
        if fullScreenWritten, let error = failReadsAfterFullScreenWrite { throw error }
        var list = try inner.windows(of: pid)
        for i in list.indices {
            guard let p = pending[list[i].ref] else { continue }
            if p.left > 0 {
                pending[list[i].ref] = (p.value, p.left == Int.max ? p.left : p.left - 1)
                list[i].fullScreen = !p.value
            } else {
                pending[list[i].ref] = nil
            }
        }
        return list
    }

    func frontToBackFrames() -> [ZOrderEntry] { inner.frontToBackFrames() }
    func frame(of window: SysWindowRef) throws -> Rect { try inner.frame(of: window) }
    func setPosition(_ window: SysWindowRef, x: Double, y: Double) throws { try inner.setPosition(window, x: x, y: y) }
    func setSize(_ window: SysWindowRef, width: Double, height: Double) throws {
        try inner.setSize(window, width: width, height: height)
    }
    func setMinimized(_ window: SysWindowRef, _ value: Bool) throws { try inner.setMinimized(window, value) }
    func setFullScreen(_ window: SysWindowRef, _ value: Bool) throws {
        try inner.setFullScreen(window, value)
        fullScreenWritten = true
        pending[window] = (value, hiddenPolls)
    }
    func raise(_ window: SysWindowRef) throws { try inner.raise(window) }
}
