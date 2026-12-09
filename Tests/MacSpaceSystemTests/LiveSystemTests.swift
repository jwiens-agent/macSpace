import MacSpaceCore
import MacSpaceSystem
import XCTest

/// Tests that need no permission, no window and no display: the write side is still T14, the clock and the
/// window registry are plain code. Live reads are checked by the owner (docs/OWNER_GUIDE.md, Checklist T13).
final class LiveSystemTests: XCTestCase {
    private func assertNotImplemented(
        _ body: () throws -> Void,
        _ name: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        XCTAssertThrowsError(try body(), name, file: file, line: line) { error in
            guard case .notImplemented? = error as? SystemError else {
                return XCTFail("\(name) threw \(error), expected notImplemented", file: file, line: line)
            }
        }
    }

    func testWindowWriteMethodsAreNotImplemented() {
        let windows = AXWindowSystem()
        let ref = WindowRef(raw: 1)
        assertNotImplemented({ try windows.setPosition(ref, x: 0, y: 0) }, "setPosition")
        assertNotImplemented({ try windows.setSize(ref, width: 10, height: 10) }, "setSize")
        assertNotImplemented({ try windows.setMinimized(ref, true) }, "setMinimized")
        assertNotImplemented({ try windows.setFullScreen(ref, true) }, "setFullScreen")
        assertNotImplemented({ try windows.raise(ref) }, "raise")
    }

    func testWorkspaceWriteMethodsAreNotImplemented() {
        let workspace = WorkspaceAppProvider()
        assertNotImplemented({ _ = try workspace.launch(AppLocation(path: "/Applications/Nothing.app")) }, "launch")
        assertNotImplemented({ try workspace.setHidden(pid: 1, true) }, "setHidden")
        assertNotImplemented({ try workspace.activate(pid: 1) }, "activate")
    }

    func testFrameOfUnknownWindowIsWindowGone() {
        let ref = WindowRef(raw: 99)
        XCTAssertThrowsError(try AXWindowSystem().frame(of: ref)) { error in
            XCTAssertEqual(error as? SystemError, .windowGone(ref))
        }
    }

    func testLiveServicesWiresEveryWriteMethodToNotImplemented() {
        let services = LiveServices.make()
        assertNotImplemented({ _ = try services.workspace.launch(AppLocation(path: "/x")) }, "launch")
        assertNotImplemented({ try services.windows.raise(WindowRef(raw: 1)) }, "raise")
    }

    func testLocateAppFindsNothingWithoutIdOrPath() {
        XCTAssertNil(WorkspaceAppProvider().locateApp(bundleId: nil, bundlePath: nil))
        XCTAssertNil(WorkspaceAppProvider().locateApp(bundleId: nil, bundlePath: "/no/such/App.app"))
    }

    func testRunLoopClockSleepsAtLeastTheRequestedTime() {
        let clock = RunLoopClock()
        let start = clock.now()
        clock.sleep(0.2)
        let elapsed = clock.now() - start
        XCTAssertGreaterThanOrEqual(elapsed, 0.19)
        XCTAssertLessThan(elapsed, 5)
    }

    func testRunLoopClockSleepZeroReturns() {
        RunLoopClock().sleep(0)
    }
}
