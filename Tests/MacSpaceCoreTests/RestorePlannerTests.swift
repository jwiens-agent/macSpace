import MacSpaceCore
import MacSpaceTestSupport
import XCTest

final class RestorePlannerTests: XCTestCase {
    // MARK: Helpers

    private typealias B = LayoutBuilder

    private func win(
        _ title: String, x: Double = 100, y: Double = 100, w: Double = 800, h: Double = 600,
        display: String = B.mainDisplayId, minimized: Bool = false, fullScreen: Bool = false, order: Int = 0
    ) -> WindowEntry {
        B.window(
            title, x: x, y: y, width: w, height: h, displayId: display, minimized: minimized,
            fullScreen: fullScreen, order: order)
    }

    private func app(
        _ pid: Int32, _ name: String, id: String? = nil, path: String? = nil, hidden: Bool = false,
        regular: Bool = true
    ) -> RunningApp {
        RunningApp(pid: pid, name: name, bundleId: id, bundlePath: path, hidden: hidden, isRegular: regular)
    }

    private func live(
        _ ref: Int, _ title: String, minimized: Bool = false, fullScreen: Bool = false, standard: Bool = true
    ) -> LiveWindow {
        LiveWindow(
            ref: WindowRef(raw: ref), title: title, frame: Rect(x: 5, y: 5, width: 50, height: 50),
            isStandard: standard, minimized: minimized, fullScreen: fullScreen)
    }

    private func plan(
        _ layout: Layout, displays: [DisplayInfo]? = nil, running: [RunningApp] = [],
        windows: [Int32: [LiveWindow]] = [:], installed: [String: String] = [:]
    ) -> RestorePlan {
        RestorePlanner.plan(
            layout: layout, displays: displays ?? layout.displays, running: running, liveWindows: windows,
            locate: { id, path in
                if let id = id, let p = installed[id] { return AppLocation(path: p) }
                if let path = path, installed.values.contains(path) { return AppLocation(path: path) }
                return nil
            })
    }

    private func target(_ ref: Int, _ app: String, _ title: String) -> WindowTarget {
        WindowTarget(ref: WindowRef(raw: ref), app: app, title: title)
    }

    // MARK: AC1 app status

    func testStatusRunningByBundleId() {
        let layout = B.singleDisplay().app("Safari", bundleId: "com.apple.Safari", windows: [win("A")]).build()
        let p = plan(layout, running: [app(7, "Safari", id: "com.apple.Safari")], windows: [7: [live(1, "A")]])
        XCTAssertEqual(p.apps[0].status, .running(pid: 7))
        XCTAssertEqual(p.apps[0].windows[0].match, .live(WindowRef(raw: 1), by: .title))
    }

    func testStatusRunningByPathWhenBundleIdAbsent() {
        let layout = B.singleDisplay().app("Tool", bundlePath: "/Applications/Tool.app", windows: [win("A")]).build()
        let p = plan(
            layout, running: [app(8, "Tool", id: "x.tool", path: "/Applications/Tool.app")],
            windows: [8: [live(2, "other")]])
        XCTAssertEqual(p.apps[0].status, .running(pid: 8))
        XCTAssertEqual(p.apps[0].windows[0].match, .live(WindowRef(raw: 2), by: .order))
    }

    func testStatusRunningByPathWhenBundleIdDoesNotMatch() {
        let layout = B.singleDisplay()
            .app("Tool", bundleId: "old.id", bundlePath: "/Applications/Tool.app").build()
        let p = plan(layout, running: [app(8, "Tool", id: "new.id", path: "/Applications/Tool.app")])
        XCTAssertEqual(p.apps[0].status, .running(pid: 8))
    }

    func testStatusLaunchWhenOnlyInstalled() {
        let layout = B.singleDisplay().app("Notes", bundleId: "com.apple.Notes", windows: [win("N")]).build()
        let p = plan(layout, installed: ["com.apple.Notes": "/System/Applications/Notes.app"])
        XCTAssertEqual(p.apps[0].status, .launch(AppLocation(path: "/System/Applications/Notes.app")))
        XCTAssertEqual(p.apps[0].windows[0].match, .pendingLaunch)
        XCTAssertEqual(
            p.actions, [.launch(app: "Notes", location: AppLocation(path: "/System/Applications/Notes.app"))])
    }

    func testStatusNotFoundWhenNeitherRunningNorInstalled() {
        let layout = B.singleDisplay().app("Ghost", bundleId: "no.such.app", windows: [win("G")]).build()
        let p = plan(layout)
        XCTAssertEqual(p.apps[0].status, .notFound)
        XCTAssertEqual(p.apps[0].windows[0].match, .unmatched)
        XCTAssertTrue(p.actions.isEmpty)
    }

    func testFirstRunningInstanceWinsAndNonRegularAppsAreIgnored() {
        let layout = B.singleDisplay().app("Safari", bundleId: "com.apple.Safari").build()
        let p = plan(
            layout,
            running: [
                app(1, "Helper", id: "com.apple.Safari", regular: false),
                app(2, "Safari", id: "com.apple.Safari"),
                app(3, "Safari", id: "com.apple.Safari"),
            ])
        XCTAssertEqual(p.apps[0].status, .running(pid: 2))
    }

    // MARK: AC2 target frames

    func testTargetFramesEqualDisplayMapperOutput() {
        // The saved side display is gone; its windows go to the main display, scaled and clamped.
        let layout = B.twoDisplays()
            .app("A", bundleId: "a", windows: [win("w", x: 2000, y: 100, w: 1000, h: 700, display: B.sideDisplayId)])
            .build()
        let connected = [layout.displays[0]]
        let p = plan(layout, displays: connected, running: [app(1, "A", id: "a")], windows: [1: [live(1, "w")]])
        let saved = layout.displays[1]
        let expected = DisplayMapper.mapFrame(layout.apps[0].windows[0].frame, from: saved, to: connected[0])
        XCTAssertEqual(p.apps[0].windows[0].targetFrame, expected)
        XCTAssertNotEqual(expected, layout.apps[0].windows[0].frame)
        XCTAssertEqual(p.displayMappings[1].reason, .mainFallback)
    }

    func testTargetFramesIdenticalWhetherRunningOrPendingLaunch() {
        let layout = B.twoDisplays()
            .app(
                "A", bundleId: "a",
                windows: [
                    win("w1", x: 2000, y: 100, w: 1000, h: 700, display: B.sideDisplayId, order: 0),
                    win("w2", x: 10, y: 50, w: 400, h: 300, order: 1),
                ]
            )
            .build()
        let connected = [layout.displays[0]]
        let running = plan(
            layout, displays: connected, running: [app(1, "A", id: "a")],
            windows: [1: [live(1, "w1"), live(2, "w2")]])
        let pending = plan(layout, displays: connected, installed: ["a": "/Applications/A.app"])
        XCTAssertEqual(running.apps[0].status, .running(pid: 1))
        XCTAssertEqual(pending.apps[0].status, .launch(AppLocation(path: "/Applications/A.app")))
        XCTAssertEqual(
            running.apps[0].windows.map { $0.targetFrame }, pending.apps[0].windows.map { $0.targetFrame })
        XCTAssertEqual(
            running.apps[0].windows.map { $0.targetDisplayName }, pending.apps[0].windows.map { $0.targetDisplayName })
        // The place actions of the running plan carry exactly those frames.
        let placed = running.actions.compactMap { action -> Rect? in
            if case .place(_, let frame) = action { return frame }
            return nil
        }
        XCTAssertEqual(Set(placed.map { "\($0)" }), Set(running.apps[0].windows.map { "\($0.targetFrame)" }))
    }

    func testUnchangedDisplayKeepsFrameWithoutClamp() {
        // PLAN Q5: a frame partly off the display is restored as saved when the display is unchanged.
        let layout = B.singleDisplay().app("A", bundleId: "a", windows: [win("w", x: 1400, y: 900, w: 800, h: 600)])
            .build()
        let p = plan(layout, running: [app(1, "A", id: "a")], windows: [1: [live(1, "w")]])
        XCTAssertEqual(p.apps[0].windows[0].targetFrame, Rect(x: 1400, y: 900, width: 800, height: 600))
    }

    // MARK: AC3 action order

    func testFullActionListFollowsPlanOrder() {
        let layout = B.twoDisplays()
            .app("Mail", bundleId: "mail", windows: [win("Inbox", x: 10, y: 60, w: 500, h: 400, order: 2)])
            .app(
                "Safari", bundleId: "safari",
                windows: [
                    win("A", x: 1600, y: 0, w: 900, h: 700, display: B.sideDisplayId, order: 0),
                    win("B", x: 20, y: 70, w: 600, h: 500, minimized: true, order: 3),
                ]
            )
            .app(
                "Xcode", bundleId: "xcode",
                windows: [win("X", x: 0, y: 37, w: 1512, h: 945, fullScreen: true, order: 1)]
            )
            .app("Slack", bundleId: "slack", hidden: true, windows: [win("S", x: 30, y: 80, w: 700, h: 500, order: 4)])
            .app("Notes", bundleId: "notes", hidden: true, windows: [win("N", order: 5)])
            .app("Calendar", bundleId: "cal")
            .build()
        let running = [
            app(1, "Mail", id: "mail", hidden: true),
            app(2, "Safari", id: "safari"),
            app(3, "Xcode", id: "xcode"),
            app(4, "Slack", id: "slack"),
            app(5, "Calendar", id: "cal", hidden: true),
            app(9, "Unrelated", id: "other"),
        ]
        let windows: [Int32: [LiveWindow]] = [
            1: [live(10, "Inbox")],
            2: [live(20, "A", fullScreen: true), live(21, "B")],
            3: [live(30, "X")],
            4: [live(40, "S", minimized: true)],
            9: [live(90, "Whatever")],
        ]
        let p = plan(layout, running: running, windows: windows, installed: ["notes": "/Applications/Notes.app"])

        let s = target(40, "Slack", "S")
        let b = target(21, "Safari", "B")
        let inbox = target(10, "Mail", "Inbox")
        let x = target(30, "Xcode", "X")
        let a = target(20, "Safari", "A")
        let expected: [PlannedAction] = [
            .launch(app: "Notes", location: AppLocation(path: "/Applications/Notes.app")),
            .unhide(AppTarget(name: "Mail", pid: 1)),
            .unminimize(s),
            .place(s, frame: Rect(x: 30, y: 80, width: 700, height: 500)),
            .place(b, frame: Rect(x: 20, y: 70, width: 600, height: 500)),
            .place(inbox, frame: Rect(x: 10, y: 60, width: 500, height: 400)),
            .place(x, frame: Rect(x: 0, y: 37, width: 1512, height: 945)),
            .exitFullScreen(a),
            .place(a, frame: Rect(x: 1600, y: 0, width: 900, height: 700)),
            .minimize(b),
            .enterFullScreen(x),
            .raise(s),
            .raise(inbox),
            .raise(a),
            .hide(AppTarget(name: "Slack", pid: 4)),
            .hide(AppTarget(name: "Notes", pid: nil)),
            .unhide(AppTarget(name: "Calendar", pid: 5)),
        ]
        XCTAssertEqual(p.actions, expected)
    }

    func testMinimizedLiveWindowSavedMinimizedIsUnminimizedPlacedThenMinimized() {
        let layout = B.singleDisplay().app("A", bundleId: "a", windows: [win("w", minimized: true)]).build()
        let p = plan(layout, running: [app(1, "A", id: "a")], windows: [1: [live(1, "w", minimized: true)]])
        let w = target(1, "A", "w")
        XCTAssertEqual(
            p.actions, [.unminimize(w), .place(w, frame: Rect(x: 100, y: 100, width: 800, height: 600)), .minimize(w)])
    }

    func testUnmatchedWindowsAndExtraLiveWindowsGetNoActions() {
        let layout = B.singleDisplay().app("A", bundleId: "a", windows: [win("one", order: 0), win("two", order: 1)])
            .build()
        let p = plan(
            layout, running: [app(1, "A", id: "a")], windows: [1: [live(1, "one"), live(2, "extra", standard: false)]])
        XCTAssertEqual(p.apps[0].windows[1].match, .unmatched)
        let touched = p.actions.compactMap { action -> Int? in
            switch action {
            case .place(let w, _), .raise(let w): return w.ref.raw
            default: return nil
            }
        }
        XCTAssertEqual(touched, [1, 1])
    }

    func testUnhideInStepTwoIsNotRepeatedInStepSeven() {
        let layout = B.singleDisplay().app("A", bundleId: "a", windows: [win("w")]).build()
        let p = plan(layout, running: [app(1, "A", id: "a", hidden: true)], windows: [1: [live(1, "w")]])
        let unhides = p.actions.filter { if case .unhide = $0 { return true } else { return false } }
        XCTAssertEqual(unhides, [.unhide(AppTarget(name: "A", pid: 1))])
    }

    // MARK: AC4 apps not in the layout

    func testRunningAppsNotInLayoutProduceNoActions() {
        let layout = B.singleDisplay().app("A", bundleId: "a", windows: [win("w")]).build()
        let base = plan(layout, running: [app(1, "A", id: "a")], windows: [1: [live(1, "w")]])
        let extra = plan(
            layout,
            running: [app(1, "A", id: "a"), app(2, "Other", id: "o", hidden: true), app(3, "Third", id: "t")],
            windows: [1: [live(1, "w")], 2: [live(2, "o")], 3: [live(3, "t")]])
        XCTAssertEqual(extra.actions, base.actions)
        XCTAssertEqual(extra.apps.count, 1)

        let empty = plan(B.singleDisplay().build(), running: [app(2, "Other", id: "o")], windows: [2: [live(2, "o")]])
        XCTAssertTrue(empty.actions.isEmpty)
        XCTAssertTrue(empty.apps.isEmpty)
    }

    // MARK: AC5 render

    private func goldenPlan() -> RestorePlan {
        let layout = B.singleDisplay()
            .display(
                id: "side-old", name: "Side Display", isMain: false,
                frame: Rect(x: 1512, y: -200, width: 2560, height: 1440)
            )
            .display(
                id: "gone", name: "Old Monitor", isMain: false, frame: Rect(x: 3000, y: 0, width: 756, height: 982),
                visibleFrame: Rect(x: 3000, y: 37, width: 756, height: 945)
            )
            .app(
                "Safari", bundleId: "com.apple.Safari",
                windows: [
                    win("Apple", x: 100, y: 100, w: 800, h: 600, order: 0),
                    win("Docs", x: 2000, y: 0, w: 1000, h: 700, display: "side-old", minimized: true, order: 2),
                ]
            )
            .app(
                "Notes", bundleId: "com.apple.Notes",
                windows: [win("Todo", x: 3100, y: 137, w: 300, h: 400, display: "gone", order: 1)]
            )
            .app("Ghost", bundleId: "no.such.app", windows: [win("Boo", x: 0, y: 40, w: 300, h: 300, order: 3)])
            .app(
                "Terminal", bundleId: "com.apple.Terminal", hidden: true,
                windows: [
                    win("zsh", x: 50, y: 50, w: 500, h: 400, order: 4),
                    win("vim", x: 60, y: 60, w: 500, h: 400, order: 5),
                ]
            )
            .build()
        let connected = [
            layout.displays[0],
            DisplayInfo(
                id: "side-new", name: "Side Display", isMain: false, frame: layout.displays[1].frame,
                visibleFrame: layout.displays[1].visibleFrame, scale: 2),
        ]
        return plan(
            layout, displays: connected,
            running: [app(101, "Safari", id: "com.apple.Safari"), app(102, "Terminal", id: "com.apple.Terminal")],
            windows: [101: [live(1, "Apple"), live(2, "Docs")], 102: [live(3, "zsh")]],
            installed: ["com.apple.Notes": "/System/Applications/Notes.app"])
    }

    func testRenderIsDeterministic() {
        XCTAssertEqual(goldenPlan().render(), goldenPlan().render())
    }

    func testRenderGolden() {
        let expected = """
            Displays:
              Built-in Display -> Built-in Display (same display)
              Side Display -> Side Display (same name)
              Old Monitor -> Built-in Display (main display fallback)
            Apps:
              Safari: running (pid 101)
                "Apple" -> matched by title -> 100,100 800x600 on Built-in Display
                "Docs" -> matched by title -> 2000,0 1000x700 on Side Display, minimized
              Notes: will launch (/System/Applications/Notes.app)
                "Todo" -> pending launch -> 200,137 600x400 on Built-in Display
              Ghost: not found
                "Boo" -> unmatched -> 0,40 300x300 on Built-in Display
              Terminal: running (pid 102), saved hidden
                "zsh" -> matched by title -> 50,50 500x400 on Built-in Display
                "vim" -> unmatched -> 60,60 500x400 on Built-in Display
            Actions:
              1. launch Notes (/System/Applications/Notes.app)
              2. place Terminal "zsh" at 50,50 500x400
              3. place Safari "Docs" at 2000,0 1000x700
              4. place Safari "Apple" at 100,100 800x600
              5. minimize Safari "Docs"
              6. raise Terminal "zsh"
              7. raise Safari "Apple"
              8. hide Terminal

            """
        XCTAssertEqual(goldenPlan().render(), expected)
    }

    func testRenderEmptyPlan() {
        let p = plan(B.singleDisplay().build())
        XCTAssertEqual(
            p.render(),
            "Displays:\n  Built-in Display -> Built-in Display (same display)\nApps:\n  (none)\nActions:\n  (none)\n")
    }
}
