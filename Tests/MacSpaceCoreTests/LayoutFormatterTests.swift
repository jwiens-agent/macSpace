import MacSpaceTestSupport
import XCTest

@testable import MacSpaceCore

final class LayoutFormatterTests: XCTestCase {
    private let utc = TimeZone(identifier: "UTC")!

    func testListOfNothingSaysNoLayoutsSaved() {
        XCTAssertEqual(LayoutFormatter.list([], timeZone: utc), "No layouts saved.\n")
    }

    func testListRightAlignsCountsAndShowsInvalidReasonOnOneLine() {
        let summary = LayoutSummary(capturedAt: LayoutBuilder.defaultCapturedAt, appCount: 12, windowCount: 345)
        let listings = [
            LayoutListing(name: "a", result: .success(summary)),
            LayoutListing(name: "bb", result: .failure(.invalid("line one\nline two"))),
        ]
        XCTAssertEqual(
            LayoutFormatter.list(listings, timeZone: utc),
            """
            NAME  CAPTURED          APPS  WINDOWS
            a     2023-11-14 22:13    12      345
            bb    (invalid: layout is invalid: line one line two)

            """
        )
    }

    func testCapturedDateUsesTheGivenTimeZone() {
        let date = LayoutBuilder.defaultCapturedAt
        XCTAssertEqual(LayoutFormatter.formatDate(date, timeZone: utc), "2023-11-14 22:13")
        let plus9 = TimeZone(secondsFromGMT: 9 * 3600)!
        XCTAssertEqual(LayoutFormatter.formatDate(date, timeZone: plus9), "2023-11-15 07:13")
    }

    func testNumbersDropTrailingZerosAndKeepTwoDecimals() {
        XCTAssertEqual(LayoutFormatter.number(2), "2")
        XCTAssertEqual(LayoutFormatter.number(-200), "-200")
        XCTAssertEqual(LayoutFormatter.number(1.5), "1.5")
        XCTAssertEqual(LayoutFormatter.number(0.125), "0.13")
        XCTAssertEqual(LayoutFormatter.number(-0.001), "0")
    }

    func testQuoteEscapesQuotesBackslashesAndControlCharacters() {
        XCTAssertEqual(LayoutFormatter.quote("plain"), "\"plain\"")
        XCTAssertEqual(LayoutFormatter.quote("a\"b\\c"), "\"a\\\"b\\\\c\"")
        XCTAssertEqual(LayoutFormatter.quote("l1\nl2\tx\r"), "\"l1\\nl2\\tx\\r\"")
        XCTAssertEqual(LayoutFormatter.quote("\u{1}\u{7F}"), "\"\\u{1}\\u{7f}\"")
        XCTAssertEqual(LayoutFormatter.quote("日本語 ✓"), "\"日本語 ✓\"")
        XCTAssertEqual(LayoutFormatter.quote(""), "\"\"")
    }

    func testShortIdIsTheFirstEightCharacters() {
        XCTAssertEqual(LayoutFormatter.shortId("0123456789abcdef"), "01234567")
        XCTAssertEqual(LayoutFormatter.shortId("abc"), "abc")
    }

    func testShowHandlesMissingBundleIdUnknownDisplayAndFullScreen() {
        let layout = LayoutBuilder.singleDisplay()
            .app(
                "Tool",
                bundleId: nil,
                bundlePath: "/Applications/Tool.app",
                windows: [
                    LayoutBuilder.window("", x: 0, y: 0, width: 10.5, height: 20, fullScreen: true, order: 0),
                    LayoutBuilder.window("Gone", x: 1, y: 2, width: 3, height: 4, displayId: "nope", order: 1),
                ]
            )
            .build()
        XCTAssertEqual(
            LayoutFormatter.show(layout, name: "t", timeZone: utc),
            """
            Layout 't'
              Captured: 2023-11-14 22:13
              macspace: 0.1.0
              Schema: 1

            Displays (1):
              Built-in Display [main-dis] (main)
                frame: 0,0 1512x982
                visible frame: 0,37 1512x945
                scale: 2

            Apps (1):
              Tool (no bundle id)
                0. "" 0,0 10.5x20 on Built-in Display [full screen]
                1. "Gone" 1,2 3x4 on unknown display

            """
        )
    }

    func testShowKeepsHostileTitlesOnOneLine() {
        let layout = LayoutBuilder.singleDisplay()
            .app(
                "App",
                bundleId: "x.y",
                windows: [LayoutBuilder.window("evil\nTitle\u{1B}[0m", x: 0, y: 0, width: 1, height: 1, order: 0)]
            )
            .build()
        let text = LayoutFormatter.show(layout, name: "t", timeZone: utc)
        XCTAssertTrue(text.contains("0. \"evil\\nTitle\\u{1b}[0m\" 0,0 1x1"), text)
        XCTAssertFalse(text.contains("\u{1B}"))
    }
}
