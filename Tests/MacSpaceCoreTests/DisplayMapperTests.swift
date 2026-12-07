import MacSpaceCore
import XCTest

final class DisplayMapperTests: XCTestCase {
    private func display(
        _ id: String,
        name: String = "Display",
        isMain: Bool = false,
        frame: Rect,
        visible: Rect? = nil
    ) -> DisplayInfo {
        DisplayInfo(id: id, name: name, isMain: isMain, frame: frame, visibleFrame: visible ?? frame, scale: 2)
    }

    private func rect(_ x: Double, _ y: Double, _ w: Double, _ h: Double) -> Rect {
        Rect(x: x, y: y, width: w, height: h)
    }

    private func assertInside(_ inner: Rect, _ outer: Rect, _ message: String = "", line: UInt = #line) {
        XCTAssertGreaterThanOrEqual(inner.x, outer.x, message, line: line)
        XCTAssertGreaterThanOrEqual(inner.y, outer.y, message, line: line)
        XCTAssertLessThanOrEqual(inner.x + inner.width, outer.x + outer.width, message, line: line)
        XCTAssertLessThanOrEqual(inner.y + inner.height, outer.y + outer.height, message, line: line)
    }

    // MARK: AC1

    func testSameDisplayFrameUnchangedIncludingPartlyOffScreen() {
        let d = display("A", isMain: true, frame: rect(0, 0, 1000, 800), visible: rect(0, 25, 1000, 775))
        let offScreen = rect(-300, 700, 900, 400)
        XCTAssertEqual(DisplayMapper.mapFrame(offScreen, from: d, to: d), offScreen)
        let inside = rect(10.5, 40.25, 300, 200)
        XCTAssertEqual(DisplayMapper.mapFrame(inside, from: d, to: d), inside)
    }

    // MARK: AC2

    func testSameIdArrangementMovedTranslates() {
        let saved = display("B", frame: rect(1512, -200, 2560, 1440))
        let moved = display("B", frame: rect(1000, 300, 2560, 1440))
        let mapping = DisplayMapper.target(for: saved, among: [moved])
        XCTAssertEqual(mapping.reason, .sameId)
        let result = DisplayMapper.mapFrame(rect(1600, -100, 800, 600), from: saved, to: mapping.target)
        XCTAssertEqual(result, rect(1088, 400, 800, 600))
    }

    // MARK: AC3

    func testSameIdResolutionChangedScales() {
        let saved = display("A", isMain: true, frame: rect(0, 0, 2000, 1000))
        let now = display("A", isMain: true, frame: rect(0, 0, 1000, 500))
        let result = DisplayMapper.mapFrame(rect(500, 200, 1000, 400), from: saved, to: now)
        XCTAssertEqual(result, rect(250, 100, 500, 200))
    }

    // MARK: AC4

    func testIdMissingSameNameMapsByName() {
        let saved = display("old", name: "DELL", frame: rect(0, 0, 2560, 1440))
        let main = display("m", name: "Built-in", isMain: true, frame: rect(0, 0, 1512, 982))
        let dell = display("new", name: "DELL", frame: rect(1512, 0, 1920, 1080))
        let mapping = DisplayMapper.target(for: saved, among: [main, dell])
        XCTAssertEqual(mapping.reason, .sameName)
        XCTAssertEqual(mapping.target.id, "new")
        XCTAssertEqual(mapping.saved, saved)
    }

    func testSameNamePrefersSameSizeThenFirst() {
        let saved = display("old", name: "DELL", frame: rect(0, 0, 2560, 1440))
        let small = display("small", name: "DELL", frame: rect(0, 0, 1920, 1080))
        let big = display("big", name: "DELL", frame: rect(2000, 0, 2560, 1440))
        XCTAssertEqual(DisplayMapper.target(for: saved, among: [small, big]).target.id, "big")
        let other = display("other", name: "DELL", frame: rect(5000, 0, 1280, 720))
        XCTAssertEqual(DisplayMapper.target(for: saved, among: [small, other]).target.id, "small")
    }

    func testSameIdWinsOverSameName() {
        let saved = display("X", name: "DELL", frame: rect(0, 0, 1000, 800))
        let byName = display("Y", name: "DELL", frame: rect(0, 0, 1000, 800))
        let byId = display("X", name: "Renamed", frame: rect(1000, 0, 1000, 800))
        let mapping = DisplayMapper.target(for: saved, among: [byName, byId])
        XCTAssertEqual(mapping.reason, .sameId)
        XCTAssertEqual(mapping.target.name, "Renamed")
    }

    // MARK: AC5

    func testMissingDisplayFallsBackToMain() {
        let saved = display("gone", name: "Projector", frame: rect(0, 0, 1000, 800))
        let other = display("o", name: "Other", frame: rect(0, 0, 500, 500))
        let main = display("m", name: "Main", isMain: true, frame: rect(500, 0, 500, 500))
        let mapping = DisplayMapper.target(for: saved, among: [other, main])
        XCTAssertEqual(mapping.reason, .mainFallback)
        XCTAssertEqual(mapping.target.id, "m")
    }

    func testWorkedNumericExampleScalesToDifferentResolutionMain() {
        // Saved visible frame: (0, 38, 1600, 900). Target main visible frame: (10, 25, 1920, 1080).
        // Scale x = 1920 / 1600 = 1.2, scale y = 1080 / 900 = 1.2.
        // Window (100, 138, 800, 450):
        //   x' = 10 + (100 - 0) * 1.2 = 130
        //   y' = 25 + (138 - 38) * 1.2 = 145
        //   w' = 800 * 1.2 = 960
        //   h' = 450 * 1.2 = 540
        let saved = display("gone", name: "Old", frame: rect(0, 0, 1600, 938), visible: rect(0, 38, 1600, 900))
        let main = display(
            "m",
            name: "New",
            isMain: true,
            frame: rect(0, 0, 1920, 1105),
            visible: rect(10, 25, 1920, 1080)
        )
        let mapping = DisplayMapper.target(for: saved, among: [main])
        XCTAssertEqual(mapping.reason, .mainFallback)
        let result = DisplayMapper.mapFrame(rect(100, 138, 800, 450), from: saved, to: mapping.target)
        XCTAssertEqual(result, rect(130, 145, 960, 540))
    }

    func testRoundsToNearestPoint() {
        let saved = display("a", frame: rect(0, 0, 300, 300))
        let target = display("b", frame: rect(0, 0, 100, 100))
        // 100 / 3 = 33.33 -> 33; 200 / 3 = 66.67 -> 67 (x), 10 / 3 = 3.33 -> 3, 20 / 3 = 6.67 -> 7
        XCTAssertEqual(DisplayMapper.mapFrame(rect(100, 10, 200, 20), from: saved, to: target), rect(33, 3, 67, 7))
    }

    // MARK: AC6

    func testClampShrinksOversizedFrames() {
        let v = rect(0, 25, 1000, 700)
        XCTAssertEqual(DisplayMapper.clamp(rect(0, 25, 1500, 900), to: v), rect(0, 25, 1000, 700))
        XCTAssertEqual(DisplayMapper.clamp(rect(300, 100, 2000, 300), to: v), rect(0, 100, 1000, 300))
    }

    func testClampMovesFramesOffEachEdgeInside() {
        let v = rect(100, 50, 1000, 700)
        XCTAssertEqual(DisplayMapper.clamp(rect(-50, 100, 200, 200), to: v), rect(100, 100, 200, 200))  // left
        XCTAssertEqual(DisplayMapper.clamp(rect(1000, 100, 200, 200), to: v), rect(900, 100, 200, 200))  // right
        XCTAssertEqual(DisplayMapper.clamp(rect(200, -20, 200, 200), to: v), rect(200, 50, 200, 200))  // top
        XCTAssertEqual(DisplayMapper.clamp(rect(200, 700, 200, 200), to: v), rect(200, 550, 200, 200))  // bottom
        let inside = rect(200, 100, 200, 200)
        XCTAssertEqual(DisplayMapper.clamp(inside, to: v), inside)
    }

    func testClampOnDisplaysAtNegativeCoordinates() {
        let left = rect(-1920, -200, 1920, 1080)
        XCTAssertEqual(DisplayMapper.clamp(rect(-100, 900, 400, 300), to: left), rect(-400, 580, 400, 300))
        XCTAssertEqual(DisplayMapper.clamp(rect(-3000, -500, 400, 300), to: left), rect(-1920, -200, 400, 300))
        XCTAssertEqual(DisplayMapper.clamp(rect(-1000, 0, 5000, 5000), to: left), rect(-1920, -200, 1920, 1080))
    }

    func testMapToDisplayAtNegativeCoordinates() {
        let saved = display("s", isMain: true, frame: rect(0, 0, 1000, 1000))
        let target = display("t", frame: rect(-2000, -500, 2000, 1000))
        XCTAssertEqual(
            DisplayMapper.mapFrame(rect(500, 500, 500, 500), from: saved, to: target),
            rect(-1000, 0, 1000, 500)
        )
    }

    // MARK: AC7

    func testMappedFramesAlwaysInsideTargetVisibleFrame() {
        let saved = display("s", isMain: true, frame: rect(0, 0, 1512, 982), visible: rect(0, 37, 1512, 945))
        let targets = [
            display("t1", isMain: true, frame: rect(0, 0, 1920, 1080), visible: rect(0, 25, 1920, 1055)),
            display("t2", frame: rect(-1280, 100, 1280, 720)),
            display("t3", frame: rect(3000, -800, 800, 600), visible: rect(3000, -775, 800, 575)),
        ]
        let frames = [
            rect(0, 37, 1512, 945),  // exactly the saved visible frame
            rect(100, 100, 400, 300),
            rect(-500, -500, 300, 300),  // off top-left
            rect(1400, 900, 600, 500),  // off bottom-right
            rect(0, 0, 3000, 2000),  // oversized
            rect(700, 400, 1, 1),  // tiny
            rect(10_000, 10_000, 200, 200),  // far away
            rect(-10_000, 50, 200, 200),  // far left
            rect(1500, 37, 100, 945),  // sliver off the right edge
            rect(750.5, 500.25, 333.3, 222.2),  // fractional
            rect(300, 900, 1200, 90),  // wide strip at the bottom
        ]
        var cases = 0
        for target in targets {
            for frame in frames {
                let result = DisplayMapper.mapFrame(frame, from: saved, to: target)
                assertInside(result, target.visibleFrame, "frame \(frame) -> \(target.id)")
                cases += 1
            }
        }
        XCTAssertGreaterThanOrEqual(cases, 10)
    }

    func testEmptyConnectedDisplaysMapsToSelfAndNoMainUsesFirst() {
        let saved = display("s", isMain: true, frame: rect(0, 0, 100, 100))
        XCTAssertEqual(DisplayMapper.target(for: saved, among: []).target, saved)
        let first = display("f", name: "F", frame: rect(0, 0, 50, 50))
        let second = display("g", name: "G", frame: rect(50, 0, 50, 50))
        XCTAssertEqual(DisplayMapper.target(for: saved, among: [first, second]).target.id, "f")
    }
}
