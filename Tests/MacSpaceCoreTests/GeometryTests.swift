import MacSpaceCore
import XCTest

final class GeometryTests: XCTestCase {
    func testAreaAndCenter() {
        let rect = Rect(x: 10, y: 20, width: 100, height: 50)
        XCTAssertEqual(rect.area, 5000)
        XCTAssertEqual(rect.center.x, 60)
        XCTAssertEqual(rect.center.y, 45)
    }

    func testIntersectionOverlapping() {
        let a = Rect(x: 0, y: 0, width: 100, height: 100)
        let b = Rect(x: 50, y: 25, width: 100, height: 100)
        XCTAssertEqual(a.intersection(b), Rect(x: 50, y: 25, width: 50, height: 75))
        XCTAssertEqual(b.intersection(a), a.intersection(b))
    }

    func testIntersectionContained() {
        let outer = Rect(x: 0, y: 0, width: 100, height: 100)
        let inner = Rect(x: 10, y: 10, width: 20, height: 20)
        XCTAssertEqual(outer.intersection(inner), inner)
    }

    func testIntersectionNonIntersecting() {
        let a = Rect(x: 0, y: 0, width: 100, height: 100)
        let far = Rect(x: 500, y: 500, width: 10, height: 10)
        XCTAssertNil(a.intersection(far))
    }

    func testIntersectionTouchingEdgeIsNil() {
        let a = Rect(x: 0, y: 0, width: 100, height: 100)
        let touching = Rect(x: 100, y: 0, width: 100, height: 100)
        XCTAssertNil(a.intersection(touching))
    }

    func testIntersectionWithDisplayAbovePrimary() {
        let primary = Rect(x: 0, y: 0, width: 1512, height: 982)
        let above = Rect(x: 0, y: -1080, width: 1920, height: 1080)
        let straddling = Rect(x: 100, y: -200, width: 400, height: 300)
        XCTAssertNil(primary.intersection(above))
        XCTAssertEqual(above.intersection(straddling), Rect(x: 100, y: -200, width: 400, height: 200))
        XCTAssertEqual(primary.intersection(straddling), Rect(x: 100, y: 0, width: 400, height: 100))
    }

    func testFlippedFromCocoaSimple() {
        let cocoa = Rect(x: 0, y: 0, width: 1512, height: 982)
        XCTAssertEqual(cocoa.flippedFromCocoa(primaryHeight: 982), Rect(x: 0, y: 0, width: 1512, height: 982))
    }

    func testFlippedFromCocoaMenuBarInset() {
        // A visible frame 37 points shorter than the display: Cocoa y = 0, top is cut by the menu bar.
        let cocoa = Rect(x: 0, y: 0, width: 1512, height: 945)
        XCTAssertEqual(cocoa.flippedFromCocoa(primaryHeight: 982), Rect(x: 0, y: 37, width: 1512, height: 945))
    }

    func testFlippedFromCocoaDisplayAbovePrimaryGivesNegativeY() {
        // Cocoa: a 1080-high display sitting directly above a 982-high primary has y = 982.
        let cocoa = Rect(x: 0, y: 982, width: 1920, height: 1080)
        let flipped = cocoa.flippedFromCocoa(primaryHeight: 982)
        XCTAssertEqual(flipped, Rect(x: 0, y: -1080, width: 1920, height: 1080))
    }

    func testFlippedFromCocoaDisplayBelowPrimaryGivesLargePositiveY() {
        let cocoa = Rect(x: 0, y: -1080, width: 1920, height: 1080)
        XCTAssertEqual(cocoa.flippedFromCocoa(primaryHeight: 982).y, 982)
    }

    func testFlipIsItsOwnInverse() {
        let rect = Rect(x: 12.5, y: -300.25, width: 640, height: 480)
        XCTAssertEqual(rect.flippedFromCocoa(primaryHeight: 982).flippedFromCocoa(primaryHeight: 982), rect)
    }

    func testIsCloseWithinTolerance() {
        let a = Rect(x: 100, y: 100, width: 800, height: 600)
        let b = Rect(x: 100.5, y: 99.5, width: 800.9, height: 599.1)
        XCTAssertTrue(a.isClose(to: b, tolerance: 1))
        XCTAssertTrue(a.isClose(to: a, tolerance: 0))
    }

    func testIsCloseOutsideTolerance() {
        let a = Rect(x: 100, y: 100, width: 800, height: 600)
        XCTAssertFalse(a.isClose(to: Rect(x: 102, y: 100, width: 800, height: 600), tolerance: 1))
        XCTAssertFalse(a.isClose(to: Rect(x: 100, y: 100, width: 800, height: 602), tolerance: 1))
    }

    func testIsCloseBoundaryIsInclusive() {
        let a = Rect(x: 0, y: 0, width: 10, height: 10)
        XCTAssertTrue(a.isClose(to: Rect(x: 1, y: 0, width: 10, height: 10), tolerance: 1))
    }
}
