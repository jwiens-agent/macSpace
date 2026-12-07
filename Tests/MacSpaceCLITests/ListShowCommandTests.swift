import MacSpaceCore
import MacSpaceTestSupport
import XCTest

final class ListShowCommandTests: XCTestCase {
    // MARK: list

    func testListOnMissingDirectoryPrintsNoLayoutsSaved() throws {
        let result = try CLIHarness().run(["list"])
        XCTAssertEqual(result.code, 0)
        XCTAssertEqual(result.out, "No layouts saved.\n")
        XCTAssertEqual(result.err, "")
    }

    func testListOnEmptyDirectoryPrintsNoLayoutsSaved() throws {
        let harness = try CLIHarness()
        try FileManager.default.createDirectory(at: harness.directory, withIntermediateDirectories: true)
        let result = harness.run(["list"])
        XCTAssertEqual(result.code, 0)
        XCTAssertEqual(result.out, "No layouts saved.\n")
    }

    func testListOfValidLayoutsMatchesGoldenText() throws {
        let harness = try CLIHarness()
        try harness.save("work")
        try harness.save("home", LayoutBuilder.singleDisplay())
        let result = harness.run(["list"])
        XCTAssertEqual(result.code, 0)
        XCTAssertEqual(
            result.out,
            """
            NAME  CAPTURED          APPS  WINDOWS
            home  2023-11-14 22:13     0        0
            work  2023-11-14 22:13     2        2

            """
        )
        XCTAssertEqual(result.err, "")
    }

    func testListOfMixedValidityMatchesGoldenTextAndExitsZero() throws {
        let harness = try CLIHarness()
        try harness.save("work")
        try harness.writeRaw("broken", "{}")
        try harness.writeSchemaVersion(2, as: "newer")
        let result = harness.run(["list"])
        XCTAssertEqual(result.code, 0)
        XCTAssertEqual(
            result.out,
            """
            NAME    CAPTURED          APPS  WINDOWS
            broken  (invalid: layout has no integer schemaVersion)
            newer   (invalid: layout uses schema version 2; this macspace supports version 1. Upgrade macspace.)
            work    2023-11-14 22:13     2        2

            """
        )
        XCTAssertEqual(result.err, "")
    }

    func testListShowsNotJsonFileAsInvalid() throws {
        let harness = try CLIHarness()
        try harness.writeRaw("junk", "this is not json")
        let result = harness.run(["list"])
        XCTAssertEqual(result.code, 0)
        XCTAssertTrue(result.out.contains("junk  (invalid: layout is not valid JSON"))
    }

    // MARK: show

    func testShowMissingExitsThreeWithMessageOnStderr() throws {
        let result = try CLIHarness().run(["show", "missing"])
        XCTAssertEqual(result.code, 3)
        XCTAssertEqual(result.out, "")
        XCTAssertEqual(result.err, "layout 'missing' not found\n")
    }

    func testShowNewerSchemaExitsThreeWithLayoutPrefixAndUpgradeMessage() throws {
        let harness = try CLIHarness()
        try harness.writeSchemaVersion(2, as: "newer")
        let result = harness.run(["show", "newer"])
        XCTAssertEqual(result.code, 3)
        XCTAssertEqual(result.out, "")
        XCTAssertTrue(result.err.hasPrefix("layout 'newer': "), result.err)
        XCTAssertTrue(result.err.contains("Upgrade macspace"), result.err)
        XCTAssertTrue(result.err.contains("schema version 2"), result.err)
    }

    func testShowMissingSchemaVersionHasLayoutPrefix() throws {
        let harness = try CLIHarness()
        try harness.writeRaw("noversion", "{}")
        let result = harness.run(["show", "noversion"])
        XCTAssertEqual(result.code, 3)
        XCTAssertEqual(result.err, "layout 'noversion': layout has no integer schemaVersion\n")
    }

    func testShowMalformedJSONExitsThree() throws {
        let harness = try CLIHarness()
        try harness.writeRaw("junk", "not json at all")
        let result = harness.run(["show", "junk"])
        XCTAssertEqual(result.code, 3)
        XCTAssertEqual(result.out, "")
        XCTAssertTrue(result.err.contains("not valid JSON"))
    }

    func testShowSemanticallyInvalidLayoutExitsThree() throws {
        let harness = try CLIHarness()
        // A layout with no display at all fails validation when it is loaded.
        try harness.writeRaw(
            "empty",
            #"{"schemaVersion":1,"macspaceVersion":"0.1.0","capturedAt":"2023-11-14T22:13:20Z","displays":[],"apps":[]}"#
        )
        let result = harness.run(["show", "empty"])
        XCTAssertEqual(result.code, 3)
        XCTAssertEqual(result.out, "")
        XCTAssertFalse(result.err.isEmpty)
    }

    func testShowValidLayoutMatchesGoldenText() throws {
        let harness = try CLIHarness()
        try harness.save("work")
        let result = harness.run(["show", "work"])
        XCTAssertEqual(result.code, 0)
        XCTAssertEqual(
            result.out,
            """
            Layout 'work'
              Captured: 2023-11-14 22:13
              macspace: 0.1.0
              Schema: 1

            Displays (2):
              Built-in Display [main-dis] (main)
                frame: 0,0 1512x982
                visible frame: 0,37 1512x945
                scale: 2
              Side Display [side-dis]
                frame: 1512,-200 2560x1440
                visible frame: 1512,-200 2560x1440
                scale: 2

            Apps (2):
              Safari (com.apple.Safari)
                0. "Apple" 100,100 800x600 on Built-in Display
                1. "Say \\"hi\\"" 1612,-100 1000x700 on Side Display [minimized]
              Notes (com.apple.Notes) [hidden]
                (no windows)

            """
        )
        XCTAssertEqual(result.err, "")
    }
}
