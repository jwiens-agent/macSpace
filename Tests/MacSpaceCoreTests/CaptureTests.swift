import MacSpaceCore
import MacSpaceTestSupport
import XCTest

final class CaptureTests: XCTestCase {
    private let mainDisplay = DisplayInfo(
        id: "main", name: "Main", isMain: true,
        frame: Rect(x: 0, y: 0, width: 1000, height: 800),
        visibleFrame: Rect(x: 0, y: 25, width: 1000, height: 775), scale: 2)
    // To the left of main: negative x, and 100 points higher.
    private let leftDisplay = DisplayInfo(
        id: "left", name: "Left", isMain: false,
        frame: Rect(x: -1200, y: -100, width: 1200, height: 900),
        visibleFrame: Rect(x: -1200, y: -100, width: 1200, height: 900), scale: 1)

    private var displays: [DisplayInfo] { [mainDisplay, leftDisplay] }
    private let date = Date(timeIntervalSince1970: 1_700_000_000)

    private func app(_ pid: Int32, _ name: String, regular: Bool = true, hidden: Bool = false) -> RunningApp {
        RunningApp(
            pid: pid, name: name, bundleId: "com.test.\(name)", bundlePath: "/Applications/\(name).app",
            hidden: hidden, isRegular: regular)
    }

    private func window(
        _ raw: Int, _ title: String, _ frame: Rect, standard: Bool = true, minimized: Bool = false,
        fullScreen: Bool = false
    ) -> LiveWindow {
        LiveWindow(
            ref: WindowRef(raw: raw), title: title, frame: frame, isStandard: standard, minimized: minimized,
            fullScreen: fullScreen)
    }

    private func assemble(
        _ apps: [(RunningApp, [LiveWindow])], zOrder: [ZOrderEntry] = [], capturedAt: Date? = nil,
        version: String = "9.9.9"
    ) -> Layout {
        LayoutAssembler.assemble(
            displays: displays, apps: apps, zOrder: zOrder, capturedAt: capturedAt ?? date, version: version)
    }

    private func allWindows(_ layout: Layout) -> [WindowEntry] {
        layout.apps.flatMap(\.windows)
    }

    // MARK: AC1 filtering

    func testNonRegularAppsAreExcluded() {
        let layout = assemble([
            (app(1, "Regular"), [window(1, "a", Rect(x: 0, y: 0, width: 100, height: 100))]),
            (app(2, "Agent", regular: false), [window(2, "b", Rect(x: 0, y: 0, width: 100, height: 100))]),
        ])
        XCTAssertEqual(layout.apps.map(\.name), ["Regular"])
    }

    func testNonStandardAndZeroSizeWindowsAreExcluded() {
        let layout = assemble([
            (
                app(1, "A"),
                [
                    window(1, "keep", Rect(x: 0, y: 0, width: 100, height: 100)),
                    window(2, "panel", Rect(x: 0, y: 0, width: 100, height: 100), standard: false),
                    window(3, "zero-w", Rect(x: 0, y: 0, width: 0, height: 100)),
                    window(4, "zero-h", Rect(x: 0, y: 0, width: 100, height: 0)),
                ]
            )
        ])
        XCTAssertEqual(allWindows(layout).map(\.title), ["keep"])
    }

    func testRegularAppWithoutWindowsIsIncludedWithMetadata() {
        let layout = assemble([(app(1, "Empty", hidden: true), [])])
        XCTAssertEqual(layout.apps.count, 1)
        XCTAssertEqual(layout.apps[0].name, "Empty")
        XCTAssertEqual(layout.apps[0].bundleId, "com.test.Empty")
        XCTAssertEqual(layout.apps[0].bundlePath, "/Applications/Empty.app")
        XCTAssertTrue(layout.apps[0].hidden)
        XCTAssertEqual(layout.apps[0].windows, [])
    }

    func testWindowStateAndTitleAreCopied() {
        let layout = assemble([
            (app(1, "A"), [window(1, "", Rect(x: 5, y: 6, width: 100, height: 100), minimized: true, fullScreen: true)])
        ])
        let entry = layout.apps[0].windows[0]
        XCTAssertEqual(entry.title, "")
        XCTAssertTrue(entry.minimized)
        XCTAssertTrue(entry.fullScreen)
        XCTAssertEqual(entry.frame, Rect(x: 5, y: 6, width: 100, height: 100))
    }

    // MARK: AC2 display assignment

    func testWindowSpanningTwoDisplaysGoesToLargerOverlap() {
        // 300 wide, 100 points on the left display and 200 on main.
        let spanning = Rect(x: -100, y: 100, width: 300, height: 200)
        let layout = assemble([(app(1, "A"), [window(1, "w", spanning)])])
        XCTAssertEqual(layout.apps[0].windows[0].displayId, "main")
        // Mirror: 200 on the left display, 100 on main.
        let mirrored = Rect(x: -200, y: 100, width: 300, height: 200)
        let other = assemble([(app(1, "A"), [window(1, "w", mirrored)])])
        XCTAssertEqual(other.apps[0].windows[0].displayId, "left")
    }

    func testOverlapTieGoesToEarlierDisplay() {
        let tie = Rect(x: -100, y: 100, width: 200, height: 200)
        XCTAssertEqual(assemble([(app(1, "A"), [window(1, "w", tie)])]).apps[0].windows[0].displayId, "main")
        let reversed = LayoutAssembler.assemble(
            displays: [leftDisplay, mainDisplay], apps: [(app(1, "A"), [window(1, "w", tie)])], zOrder: [],
            capturedAt: date, version: "1")
        XCTAssertEqual(reversed.apps[0].windows[0].displayId, "left")
    }

    func testOffScreenWindowGoesToMainDisplay() {
        let far = Rect(x: 9000, y: 9000, width: 200, height: 200)
        let layout = assemble([(app(1, "A"), [window(1, "w", far)])])
        let entry = layout.apps[0].windows[0]
        XCTAssertEqual(entry.displayId, "main")
        XCTAssertEqual(entry.relativeFrame, far)
    }

    func testOffScreenFallsBackToMainEvenWhenMainIsNotFirst() {
        let layout = LayoutAssembler.assemble(
            displays: [leftDisplay, mainDisplay],
            apps: [(app(1, "A"), [window(1, "w", Rect(x: 9000, y: 9000, width: 10, height: 10))])],
            zOrder: [], capturedAt: date, version: "1")
        XCTAssertEqual(layout.apps[0].windows[0].displayId, "main")
    }

    func testRelativeFrameOnDisplayAtNegativeCoordinates() {
        let frame = Rect(x: -1100, y: -50, width: 400, height: 300)
        let layout = assemble([(app(1, "A"), [window(1, "w", frame)])])
        let entry = layout.apps[0].windows[0]
        XCTAssertEqual(entry.displayId, "left")
        XCTAssertEqual(entry.frame, frame)
        XCTAssertEqual(entry.relativeFrame, Rect(x: 100, y: 50, width: 400, height: 300))
    }

    func testRelativeFrameOnMainDisplayEqualsFrame() {
        let frame = Rect(x: 10, y: 20, width: 300, height: 200)
        let layout = assemble([(app(1, "A"), [window(1, "w", frame)])])
        XCTAssertEqual(layout.apps[0].windows[0].relativeFrame, frame)
    }

    // MARK: AC3 order

    func testZOrderEntriesOrderMatchedWindowsAcrossApps() {
        let a1 = Rect(x: 0, y: 0, width: 100, height: 100)
        let a2 = Rect(x: 10, y: 10, width: 100, height: 100)
        let b1 = Rect(x: 20, y: 20, width: 100, height: 100)
        let layout = assemble(
            [
                (app(1, "A"), [window(1, "a1", a1), window(2, "a2", a2)]),
                (app(2, "B"), [window(3, "b1", b1)]),
            ],
            zOrder: [
                ZOrderEntry(pid: 2, frame: b1), ZOrderEntry(pid: 1, frame: a2), ZOrderEntry(pid: 1, frame: a1),
            ])
        XCTAssertEqual(layout.apps[0].windows.map(\.order), [2, 1])
        XCTAssertEqual(layout.apps[1].windows.map(\.order), [0])
    }

    func testZOrderMatchesWithinOnePoint() {
        let frame = Rect(x: 0, y: 0, width: 100, height: 100)
        let layout = assemble(
            [
                (
                    app(1, "A"),
                    [window(1, "first", frame), window(2, "second", Rect(x: 300, y: 0, width: 100, height: 100))]
                )
            ],
            zOrder: [
                ZOrderEntry(pid: 1, frame: Rect(x: 300.9, y: -0.9, width: 100, height: 100)),
                ZOrderEntry(pid: 1, frame: Rect(x: 1, y: 1, width: 99, height: 101)),
            ])
        XCTAssertEqual(layout.apps[0].windows.map(\.order), [1, 0])
    }

    func testZOrderDoesNotMatchBeyondOnePointOrOtherPid() {
        let frame = Rect(x: 0, y: 0, width: 100, height: 100)
        let layout = assemble(
            [
                (app(1, "A"), [window(1, "a", frame)]),
                (app(2, "B"), [window(2, "b", Rect(x: 500, y: 0, width: 100, height: 100))]),
            ],
            zOrder: [
                ZOrderEntry(pid: 2, frame: frame),  // right frame, wrong pid for A
                ZOrderEntry(pid: 1, frame: Rect(x: 1.5, y: 0, width: 100, height: 100)),  // too far
            ])
        // Nothing matched, so app order then AX order.
        XCTAssertEqual(allWindows(layout).map(\.order), [0, 1])
    }

    func testIdenticalFramesAreClaimedOnePerEntryInAXOrder() {
        let frame = Rect(x: 0, y: 0, width: 100, height: 100)
        let layout = assemble(
            [(app(1, "A"), [window(1, "one", frame), window(2, "two", frame), window(3, "three", frame)])],
            zOrder: [ZOrderEntry(pid: 1, frame: frame), ZOrderEntry(pid: 1, frame: frame)])
        XCTAssertEqual(layout.apps[0].windows.map(\.order), [0, 1, 2])
    }

    func testMinimizedAndUnlistedWindowsFollowInAppThenAXOrder() {
        let f = { (x: Double) in Rect(x: x, y: 0, width: 100, height: 100) }
        let layout = assemble(
            [
                (app(1, "A"), [window(1, "a-min", f(0), minimized: true), window(2, "a-vis", f(100))]),
                (app(2, "B"), [window(3, "b-unlisted", f(200)), window(4, "b-vis", f(300))]),
                (app(3, "C"), [window(5, "c-min", f(400), minimized: true)]),
            ],
            zOrder: [ZOrderEntry(pid: 2, frame: f(300)), ZOrderEntry(pid: 1, frame: f(100))])
        let byTitle = Dictionary(uniqueKeysWithValues: allWindows(layout).map { ($0.title, $0.order) })
        XCTAssertEqual(byTitle["b-vis"], 0)
        XCTAssertEqual(byTitle["a-vis"], 1)
        XCTAssertEqual(byTitle["a-min"], 2)
        XCTAssertEqual(byTitle["b-unlisted"], 3)
        XCTAssertEqual(byTitle["c-min"], 4)
    }

    func testMinimizedWindowDoesNotStealAZOrderEntry() {
        let frame = Rect(x: 0, y: 0, width: 100, height: 100)
        let layout = assemble(
            [(app(1, "A"), [window(1, "min", frame, minimized: true), window(2, "vis", frame)])],
            zOrder: [ZOrderEntry(pid: 1, frame: frame)])
        XCTAssertEqual(layout.apps[0].windows.map(\.order), [1, 0])
    }

    func testOrderIsContiguousFromZeroWhenZOrderHasUnknownEntries() {
        let frame = Rect(x: 0, y: 0, width: 100, height: 100)
        let layout = assemble(
            [(app(1, "A"), [window(1, "a", frame), window(2, "panel", frame, standard: false)])],
            zOrder: [
                ZOrderEntry(pid: 99, frame: frame), ZOrderEntry(pid: 1, frame: frame),
                ZOrderEntry(pid: 1, frame: frame),
            ])
        XCTAssertEqual(allWindows(layout).map(\.order).sorted(), [0])
    }

    func testOrdersAreExactlyZeroToNMinusOne() {
        let f = { (x: Double) in Rect(x: x, y: 0, width: 50, height: 50) }
        let layout = assemble(
            [
                (app(1, "A"), [window(1, "1", f(0)), window(2, "2", f(60), minimized: true), window(3, "3", f(120))]),
                (app(2, "B"), [window(4, "4", f(180)), window(5, "5", f(240))]),
            ],
            zOrder: [ZOrderEntry(pid: 2, frame: f(240)), ZOrderEntry(pid: 1, frame: f(120))])
        XCTAssertEqual(allWindows(layout).map(\.order).sorted(), [0, 1, 2, 3, 4])
    }

    // MARK: AC4 metadata

    func testCapturedAtIsTruncatedToWholeSeconds() {
        let fractional = Date(timeIntervalSince1970: 1_700_000_000.987)
        let layout = assemble([], capturedAt: fractional)
        XCTAssertEqual(layout.capturedAt.timeIntervalSince1970, 1_700_000_000)
        XCTAssertEqual(layout.capturedAt.timeIntervalSince1970.rounded(.down), layout.capturedAt.timeIntervalSince1970)
    }

    func testSchemaVersionIsOneAndVersionIsGiven() {
        let layout = assemble([], version: "1.2.3")
        XCTAssertEqual(layout.schemaVersion, 1)
        XCTAssertEqual(layout.macspaceVersion, "1.2.3")
        XCTAssertEqual(layout.displays, displays)
    }

    // MARK: AC5 codec round trip

    func testAssembledLayoutPassesCodecValidationAndRoundTripsWithFractionalDate() throws {
        let fractional = Date(timeIntervalSince1970: 1_700_000_000.75)
        let f = { (x: Double, y: Double) in Rect(x: x, y: y, width: 200, height: 150) }
        let layout = assemble(
            [
                (
                    app(1, "A", hidden: true),
                    [window(1, "left", f(-1100, 0)), window(2, "main", f(50, 50), fullScreen: true)]
                ),
                (app(2, "B"), [window(3, "far", f(9000, 9000), minimized: true), window(4, "", f(300, 300))]),
                (app(3, "Empty"), []),
            ],
            zOrder: [ZOrderEntry(pid: 1, frame: f(50, 50)), ZOrderEntry(pid: 2, frame: f(300, 300))],
            capturedAt: fractional)
        let data = try LayoutCodec.encode(layout)
        let decoded = try LayoutCodec.decode(data, name: "capture-test")
        XCTAssertEqual(decoded, layout)
        XCTAssertEqual(decoded.capturedAt, Date(timeIntervalSince1970: 1_700_000_000))
    }

    func testLayoutWithNoAppsPassesCodecValidation() throws {
        let layout = assemble([])
        XCTAssertEqual(try LayoutCodec.decode(try LayoutCodec.encode(layout), name: "empty"), layout)
    }

    // MARK: CaptureService

    private func system(accessibility: Bool = true) -> FakeSystem {
        FakeSystem(displays: displays, accessibility: accessibility)
    }

    func testCaptureThrowsPermissionDeniedWithoutAccessibility() {
        let fake = system(accessibility: false)
        let service = CaptureService(services: fake.services, now: { self.date })
        XCTAssertThrowsError(try service.capture()) { error in
            XCTAssertEqual(error as? SystemError, .permissionDenied)
        }
    }

    func testCaptureReadsProvidersAndAssembles() throws {
        let fake = system()
        let safari = app(10, "Safari")
        let notes = app(11, "Notes", hidden: true)
        let agent = app(12, "Agent", regular: false)
        fake.workspace.apps = [safari, notes, agent]
        let w1 = fake.windows.makeWindow(title: "Apple", frame: Rect(x: 10, y: 10, width: 300, height: 200))
        let w2 = fake.windows.makeWindow(title: "Note", frame: Rect(x: -1100, y: 0, width: 300, height: 200))
        fake.windows.setWindows(pid: 10, [w1])
        fake.windows.setWindows(pid: 11, [w2])
        let layout = try CaptureService(services: fake.services, now: { Date(timeIntervalSince1970: 1_700_000_000.5) })
            .capture()
        XCTAssertEqual(layout.apps.map(\.name), ["Safari", "Notes"])
        XCTAssertEqual(layout.apps[0].windows[0].title, "Apple")
        XCTAssertEqual(layout.apps[0].windows[0].displayId, "main")
        XCTAssertEqual(layout.apps[1].windows[0].displayId, "left")
        XCTAssertTrue(layout.apps[1].hidden)
        // Both windows are on the fake's z-order; w2 was added last, so it is at the back.
        XCTAssertEqual(layout.apps[0].windows[0].order, 0)
        XCTAssertEqual(layout.apps[1].windows[0].order, 1)
        XCTAssertEqual(layout.capturedAt, Date(timeIntervalSince1970: 1_700_000_000))
        XCTAssertEqual(layout.macspaceVersion, MacSpaceVersion.current)
        XCTAssertEqual(layout.schemaVersion, 1)
        XCTAssertEqual(layout.displays, displays)
    }

    // AC6
    func testOneAppWindowListErrorDoesNotAbortCapture() throws {
        let fake = system()
        fake.workspace.apps = [app(10, "Broken"), app(11, "Fine")]
        let good = fake.windows.makeWindow(title: "ok", frame: Rect(x: 0, y: 0, width: 100, height: 100))
        fake.windows.setWindows(pid: 11, [good])
        fake.windows.windowListErrors[10] = .appNotRunning(10)
        let layout = try CaptureService(services: fake.services, now: { self.date }).capture()
        XCTAssertEqual(layout.apps.map(\.name), ["Broken", "Fine"])
        XCTAssertEqual(layout.apps[0].windows, [])
        XCTAssertEqual(layout.apps[1].windows.map(\.title), ["ok"])
        XCTAssertNoThrow(try LayoutCodec.decode(try LayoutCodec.encode(layout), name: "x"))
    }

    func testCaptureWithPermissionDeniedErrorOnWindowListStillSucceeds() throws {
        let fake = system()
        fake.workspace.apps = [app(10, "A")]
        fake.windows.windowListErrors[10] = .permissionDenied
        let layout = try CaptureService(services: fake.services, now: { self.date }).capture()
        XCTAssertEqual(layout.apps.count, 1)
        XCTAssertEqual(layout.apps[0].windows, [])
    }

    func testCaptureRoundTripsThroughCodec() throws {
        let fake = system()
        fake.workspace.apps = [app(10, "A")]
        let w = fake.windows.makeWindow(title: "t", frame: Rect(x: 1, y: 2, width: 300, height: 200))
        fake.windows.setWindows(pid: 10, [w])
        let layout = try CaptureService(services: fake.services, now: { Date(timeIntervalSince1970: 1_700_000_000.3) })
            .capture()
        XCTAssertEqual(try LayoutCodec.decode(try LayoutCodec.encode(layout), name: "x"), layout)
    }
}
