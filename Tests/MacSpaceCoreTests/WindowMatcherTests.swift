import MacSpaceCore
import XCTest

final class WindowMatcherTests: XCTestCase {
    private func saved(_ title: String, order: Int) -> WindowEntry {
        let frame = Rect(x: 0, y: 0, width: 100, height: 100)
        return WindowEntry(
            title: title, frame: frame, displayId: "d1", relativeFrame: frame,
            minimized: false, fullScreen: false, order: order)
    }

    private func live(_ ref: Int, _ title: String, standard: Bool = true) -> LiveWindow {
        LiveWindow(
            ref: WindowRef(raw: ref), title: title, frame: Rect(x: 0, y: 0, width: 50, height: 50),
            isStandard: standard, minimized: false, fullScreen: false)
    }

    func testTitleMatchWhenLiveOrderDiffers() {
        let s = [saved("A", order: 0), saved("B", order: 1), saved("C", order: 2)]
        let l = [live(1, "C"), live(2, "A"), live(3, "B")]
        let r = WindowMatcher.match(saved: s, live: l)
        XCTAssertEqual(r.pairs.map { $0.savedIndex }, [0, 1, 2])
        XCTAssertEqual(r.pairs.map { $0.live.ref.raw }, [2, 3, 1])
        XCTAssertEqual(r.pairs.map { $0.by }, [.title, .title, .title])
        XCTAssertTrue(r.unmatchedSaved.isEmpty)
        XCTAssertTrue(r.extraLive.isEmpty)
    }

    func testOrderFallbackForChangedTitles() {
        let s = [saved("A", order: 0), saved("B", order: 1), saved("C", order: 2)]
        let l = [live(1, "x"), live(2, "B"), live(3, "y")]
        let r = WindowMatcher.match(saved: s, live: l)
        XCTAssertEqual(r.pairs.map { $0.live.ref.raw }, [1, 2, 3])
        XCTAssertEqual(r.pairs.map { $0.by }, [.order, .title, .order])
    }

    func testDuplicateTitlesPairedInOrder() {
        let s = [saved("Doc", order: 0), saved("Doc", order: 1)]
        let l = [live(1, "Doc"), live(2, "Doc")]
        let r = WindowMatcher.match(saved: s, live: l)
        XCTAssertEqual(r.pairs.map { $0.live.ref.raw }, [1, 2])
        XCTAssertEqual(r.pairs.map { $0.by }, [.title, .title])
    }

    func testEmptyTitlesMatchByOrderOnly() {
        let s = [saved("", order: 0), saved("", order: 1)]
        let l = [live(1, "x"), live(2, "")]
        let r = WindowMatcher.match(saved: s, live: l)
        XCTAssertEqual(r.pairs.map { $0.live.ref.raw }, [1, 2])
        XCTAssertEqual(r.pairs.map { $0.by }, [.order, .order])
    }

    func testExtraLiveWindowsReturnedAndNeverPaired() {
        let s = [saved("A", order: 0)]
        let l = [live(1, "Z"), live(2, "A"), live(3, "Q")]
        let r = WindowMatcher.match(saved: s, live: l)
        XCTAssertEqual(r.pairs.map { $0.live.ref.raw }, [2])
        XCTAssertEqual(r.extraLive, [WindowRef(raw: 1), WindowRef(raw: 3)])
        XCTAssertTrue(r.unmatchedSaved.isEmpty)
    }

    func testMissingWindowsReportedUnmatched() {
        let s = [saved("A", order: 0), saved("B", order: 1), saved("C", order: 2)]
        let l = [live(1, "B")]
        let r = WindowMatcher.match(saved: s, live: l)
        XCTAssertEqual(r.pairs.map { $0.savedIndex }, [1])
        XCTAssertEqual(r.unmatchedSaved, [0, 2])
        XCTAssertTrue(r.extraLive.isEmpty)
    }

    func testNonStandardLiveWindowsIgnored() {
        let s = [saved("A", order: 0)]
        let l = [live(1, "A", standard: false), live(2, "other")]
        let r = WindowMatcher.match(saved: s, live: l)
        XCTAssertEqual(r.pairs.map { $0.live.ref.raw }, [2])
        XCTAssertEqual(r.pairs.map { $0.by }, [.order])
        XCTAssertFalse(r.extraLive.contains(WindowRef(raw: 1)))
        XCTAssertTrue(r.extraLive.isEmpty)
    }

    func testSavedSortedByOrderAndIndicesRefSavedArray() {
        let s = [saved("", order: 1), saved("", order: 0)]
        let l = [live(1, "p"), live(2, "q")]
        let r = WindowMatcher.match(saved: s, live: l)
        XCTAssertEqual(r.pairs.map { $0.savedIndex }, [1, 0])
        XCTAssertEqual(r.pairs.map { $0.live.ref.raw }, [1, 2])
    }

    func testEmptyInputs() {
        let r = WindowMatcher.match(saved: [], live: [])
        XCTAssertEqual(r, WindowMatchResult(pairs: [], unmatchedSaved: [], extraLive: []))
    }
}
