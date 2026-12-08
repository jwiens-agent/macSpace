import Foundation
import MacSpaceCore
import XCTest

final class LayoutCodecTests: XCTestCase {
    private static let validNames = [
        "two-displays", "single-display", "hidden-minimized-fullscreen", "untitled-and-duplicate-titles",
        "hostile-strings", "no-windows-app", "unknown-keys", "hostile-comments",
    ]

    private func fixture(_ kind: String, _ name: String) throws -> Data {
        let base = try XCTUnwrap(Bundle.module.resourceURL)
        let url = base.appendingPathComponent("Fixtures/layouts/\(kind)/\(name).json")
        return try Data(contentsOf: url)
    }

    private func encodedString(_ layout: Layout) throws -> String {
        try XCTUnwrap(String(data: LayoutCodec.encode(layout), encoding: .utf8))
    }

    // MARK: AC1

    func testEveryValidFixtureDecodes() throws {
        for name in Self.validNames {
            XCTAssertNoThrow(try LayoutCodec.decode(fixture("valid", name), name: name), name)
        }
    }

    func testValidFixtureDirectoryIsFullyCovered() throws {
        let base = try XCTUnwrap(Bundle.module.resourceURL)
        let dir = base.appendingPathComponent("Fixtures/layouts/valid")
        let onDisk = try FileManager.default.contentsOfDirectory(atPath: dir.path)
            .filter { $0.hasSuffix(".json") }
            .map { String($0.dropLast(".json".count)) }
        XCTAssertEqual(Set(onDisk), Set(Self.validNames))
    }

    func testRoundTripIsEqualAndByteStable() throws {
        for name in Self.validNames {
            let original = try LayoutCodec.decode(fixture("valid", name), name: name)
            let encoded = try LayoutCodec.encode(original)
            let decoded = try LayoutCodec.decode(encoded, name: name)
            XCTAssertEqual(decoded, original, name)
            XCTAssertEqual(try LayoutCodec.encode(decoded), encoded, name)
        }
    }

    func testFractionalFramesSurviveRoundTrip() throws {
        let layout = try LayoutCodec.decode(fixture("valid", "two-displays"), name: "two-displays")
        let frame = layout.apps[0].windows[0].frame
        XCTAssertEqual(frame.width, 1280.5)
        XCTAssertEqual(frame.height, 1400.25)
        let again = try LayoutCodec.decode(LayoutCodec.encode(layout), name: "two-displays")
        XCTAssertEqual(again.apps[0].windows[0].frame, frame)
        XCTAssertEqual(again.apps[1].windows[1].frame.x, 140.75)
    }

    func testHostileStringsSurviveRoundTrip() throws {
        let layout = try LayoutCodec.decode(fixture("valid", "hostile-strings"), name: "hostile")
        let title = layout.apps[0].windows[0].title
        for needle in ["\"", "\\", "$HOME", "`date`", "'single'", "\n", "\t", "\u{1F600}"] {
            XCTAssertTrue(title.contains(needle), "title lacks \(needle.debugDescription)")
        }
        XCTAssertTrue(layout.apps[0].name.contains("\u{1F680}"))
        XCTAssertTrue(layout.displays[0].name.contains("`y`"))
        let again = try LayoutCodec.decode(LayoutCodec.encode(layout), name: "hostile")
        XCTAssertEqual(again, layout)
    }

    func testFixtureContentsMatchExpectations() throws {
        let hidden = try LayoutCodec.decode(fixture("valid", "hidden-minimized-fullscreen"), name: "h")
        XCTAssertTrue(hidden.apps[0].windows[0].fullScreen)
        XCTAssertTrue(hidden.apps[1].hidden)
        XCTAssertTrue(hidden.apps[1].windows[0].minimized)
        XCTAssertNil(hidden.apps[2].bundleId)
        XCTAssertNotNil(hidden.apps[2].bundlePath)

        let untitled = try LayoutCodec.decode(fixture("valid", "untitled-and-duplicate-titles"), name: "u")
        XCTAssertEqual(untitled.apps[0].windows.map(\.title), ["", "", "Untitled", "Untitled"])

        let none = try LayoutCodec.decode(fixture("valid", "no-windows-app"), name: "n")
        XCTAssertTrue(none.apps[0].windows.isEmpty)

        let two = try LayoutCodec.decode(fixture("valid", "two-displays"), name: "t")
        XCTAssertEqual(two.displays.count, 2)
        XCTAssertEqual(two.displays[1].frame.y, -200)
    }

    // MARK: AC2

    func testInvalidFixturesThrowSpecificCases() throws {
        let table: [(String, (LayoutError) -> Bool)] = [
            ("newer-schema", { $0 == .unsupportedSchemaVersion(found: 2, supported: 1) }),
            ("zero-schema", { $0 == .unsupportedSchemaVersion(found: 0, supported: 1) }),
            ("missing-schema", { $0 == .missingSchemaVersion }),
            ("not-json", { if case .malformedJSON = $0 { return true } else { return false } }),
            ("missing-displays-key", { self.isInvalid($0, containing: "displays") }),
            ("no-main-display", { self.isInvalid($0, containing: "main") }),
            ("two-main-displays", { self.isInvalid($0, containing: "main") }),
            ("dangling-display-id", { self.isInvalid($0, containing: "DEAD-BEEF") }),
            ("zero-size-frame", { self.isInvalid($0, containing: "zero or negative size") }),
            ("duplicate-order", { self.isInvalid($0, containing: "duplicate window order") }),
            ("app-without-bundle", { self.isInvalid($0, containing: "neither bundleId nor bundlePath") }),
        ]
        for (name, matches) in table {
            let data = try fixture("invalid", name)
            XCTAssertThrowsError(try LayoutCodec.decode(data, name: name), name) { error in
                guard let layoutError = error as? LayoutError else {
                    return XCTFail("\(name): threw non-LayoutError \(error)")
                }
                XCTAssertTrue(matches(layoutError), "\(name): got \(layoutError)")
            }
        }
    }

    func testInvalidFixtureDirectoryIsFullyCovered() throws {
        let base = try XCTUnwrap(Bundle.module.resourceURL)
        let dir = base.appendingPathComponent("Fixtures/layouts/invalid")
        let onDisk = try FileManager.default.contentsOfDirectory(atPath: dir.path).filter { $0.hasSuffix(".json") }
        XCTAssertEqual(onDisk.count, 11)
    }

    private func isInvalid(_ error: LayoutError?, containing text: String) -> Bool {
        if case .invalid(let detail)? = error { return detail.contains(text) }
        return false
    }

    func testNewerSchemaMessage() throws {
        let data = try fixture("invalid", "newer-schema")
        XCTAssertThrowsError(try LayoutCodec.decode(data, name: "future")) { error in
            XCTAssertEqual(error as? LayoutError, .unsupportedSchemaVersion(found: 2, supported: 1))
            let message = (error as? LayoutError)?.message ?? ""
            XCTAssertTrue(message.contains("Upgrade macspace"), message)
            XCTAssertTrue(message.contains("schema version 2"), message)
            XCTAssertTrue(message.contains("supports version 1"), message)
        }
    }

    func testZeroSchemaMessage() {
        XCTAssertEqual(
            LayoutError.unsupportedSchemaVersion(found: 0, supported: 1).message, "unknown schema version 0")
    }

    func testVersionIsCheckedBeforeFullDecode() throws {
        // A v2 file whose body would not decode as v1 must still get the version error.
        let data = Data(#"{"schemaVersion": 2, "somethingNew": [1, 2, 3]}"#.utf8)
        XCTAssertThrowsError(try LayoutCodec.decode(data, name: "x")) { error in
            XCTAssertEqual(error as? LayoutError, .unsupportedSchemaVersion(found: 2, supported: 1))
        }
    }

    func testNonIntegerSchemaVersionIsMissing() {
        for text in [#"{"schemaVersion": "1"}"#, #"{"schemaVersion": 1.5}"#, #"{"schemaVersion": true}"#] {
            XCTAssertThrowsError(try LayoutCodec.decode(Data(text.utf8), name: "x"), text) { error in
                XCTAssertEqual(error as? LayoutError, .missingSchemaVersion, text)
            }
        }
    }

    func testTopLevelNonObjectIsMalformed() {
        XCTAssertThrowsError(try LayoutCodec.decode(Data("[1, 2]".utf8), name: "x")) { error in
            guard case .malformedJSON = error as? LayoutError else { return XCTFail("\(error)") }
        }
    }

    func testEmptyDataIsMalformed() {
        XCTAssertThrowsError(try LayoutCodec.decode(Data(), name: "x")) { error in
            guard case .malformedJSON = error as? LayoutError else { return XCTFail("\(error)") }
        }
    }

    func testEveryErrorHasANonEmptyMessage() {
        let errors: [LayoutError] = [
            .notFound("work"), .unreadable("permission denied"), .malformedJSON("oops"),
            .missingSchemaVersion, .unsupportedSchemaVersion(found: 2, supported: 1), .invalid("bad"),
        ]
        for error in errors {
            XCTAssertFalse(error.message.isEmpty)
        }
        XCTAssertTrue(LayoutError.notFound("work").message.contains("work"))
    }

    func testInvalidMessagesNameTheLayout() throws {
        let data = try fixture("invalid", "no-main-display")
        XCTAssertThrowsError(try LayoutCodec.decode(data, name: "mylayout")) { error in
            XCTAssertTrue((error as? LayoutError)?.message.contains("mylayout") ?? false)
        }
    }

    // MARK: AC3

    func testUnknownKeysAtEveryLevelAreIgnored() throws {
        let withExtras = try LayoutCodec.decode(fixture("valid", "unknown-keys"), name: "extras")
        let plain = try LayoutCodec.decode(fixture("valid", "two-displays"), name: "plain")
        XCTAssertEqual(withExtras, plain)
    }

    func testFixtureReallyHasUnknownKeysAtEveryLevel() throws {
        let json = try XCTUnwrap(
            JSONSerialization.jsonObject(with: fixture("valid", "unknown-keys")) as? [String: Any])
        XCTAssertNotNil(json["extraTop"])
        let displays = try XCTUnwrap(json["displays"] as? [[String: Any]])
        XCTAssertNotNil(displays[0]["extraDisplay"])
        XCTAssertNotNil((displays[0]["frame"] as? [String: Any])?["extraRect"])
        let apps = try XCTUnwrap(json["apps"] as? [[String: Any]])
        XCTAssertNotNil(apps[0]["extraApp"])
        let windows = try XCTUnwrap(apps[0]["windows"] as? [[String: Any]])
        XCTAssertNotNil(windows[0]["contents"])
    }

    // MARK: AC4

    private func sampleLayout() -> Layout {
        let frame = Rect(x: 0, y: 0, width: 100, height: 80)
        let display = DisplayInfo(id: "D1", name: "Main", isMain: true, frame: frame, visibleFrame: frame, scale: 2)
        let window = WindowEntry(
            title: "t", frame: frame, displayId: "D1", relativeFrame: frame, minimized: false, fullScreen: false,
            order: 0)
        let app = AppEntry(name: "A", bundleId: "com.a", bundlePath: "/A.app", hidden: false, windows: [window])
        return Layout(
            capturedAt: Date(timeIntervalSince1970: 1_796_660_102.75), displays: [display], apps: [app])
    }

    func testEncodedKeysAreSortedAndCamelCase() throws {
        let text = try encodedString(sampleLayout())
        let topLevel = ["apps", "capturedAt", "displays", "macspaceVersion", "schemaVersion"]
        let positions = try topLevel.map { key -> String.Index in
            try XCTUnwrap(text.range(of: "\"\(key)\"")?.lowerBound, key)
        }
        XCTAssertEqual(positions, positions.sorted())
        let windowKeys = ["displayId", "frame", "fullScreen", "minimized", "order", "relativeFrame", "title"]
        let windowPositions = try windowKeys.map { key -> String.Index in
            try XCTUnwrap(text.range(of: "\"\(key)\"")?.lowerBound, key)
        }
        XCTAssertEqual(windowPositions, windowPositions.sorted())
        for camel in ["bundleId", "bundlePath", "visibleFrame", "isMain", "relativeFrame", "fullScreen"] {
            XCTAssertTrue(text.contains("\"\(camel)\""), camel)
        }
        XCTAssertFalse(text.contains("_"))
    }

    func testEncodedOutputIsPrettyPrintedUTF8() throws {
        let text = try encodedString(sampleLayout())
        XCTAssertTrue(text.contains("\n  \"apps\""))
    }

    func testCapturedAtIsISO8601WholeSecondsUTC() throws {
        let text = try encodedString(sampleLayout())
        let pattern = #""capturedAt" : "\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z""#
        XCTAssertNotNil(text.range(of: pattern, options: .regularExpression), text)
        XCTAssertFalse(text.contains("capturedAt\" : \"2026-12-07T16:15:02."))
    }

    func testCapturedAtKnownValue() throws {
        var layout = sampleLayout()
        layout.capturedAt = Date(timeIntervalSince1970: 1_796_660_102)
        let text = try encodedString(layout)
        XCTAssertTrue(text.contains("\"capturedAt\" : \"2026-12-07T16:15:02Z\""), text)
    }

    func testDecodedFixtureDate() throws {
        let layout = try LayoutCodec.decode(fixture("valid", "two-displays"), name: "t")
        XCTAssertEqual(layout.capturedAt, Date(timeIntervalSince1970: 1_796_660_102))
    }

    func testNilBundleFieldsAreOmittedNotNull() throws {
        var layout = sampleLayout()
        layout.apps[0].bundlePath = nil
        let text = try encodedString(layout)
        XCTAssertFalse(text.contains("bundlePath"))
        XCTAssertFalse(text.contains("null"))
    }

    func testDefaultVersionsComeFromConstants() {
        let layout = sampleLayout()
        XCTAssertEqual(layout.schemaVersion, MacSpaceVersion.schemaVersion)
        XCTAssertEqual(layout.macspaceVersion, MacSpaceVersion.current)
    }

    // MARK: Semantic validation (direct cases beyond the fixtures)

    func testEmptyDisplaysIsInvalid() throws {
        var layout = sampleLayout()
        layout.apps = []
        layout.displays = []
        XCTAssertThrowsError(try LayoutCodec.decode(LayoutCodec.encode(layout), name: "x")) { error in
            XCTAssertTrue(self.isInvalid(error as? LayoutError, containing: "displays"))
        }
    }

    func testDuplicateDisplayIdIsInvalid() throws {
        var layout = sampleLayout()
        var second = layout.displays[0]
        second.isMain = false
        layout.displays.append(second)
        XCTAssertThrowsError(try LayoutCodec.decode(LayoutCodec.encode(layout), name: "x")) { error in
            XCTAssertTrue(self.isInvalid(error as? LayoutError, containing: "duplicate display"))
        }
    }

    func testNonPositiveScaleIsInvalid() throws {
        var layout = sampleLayout()
        layout.displays[0].scale = 0
        XCTAssertThrowsError(try LayoutCodec.decode(LayoutCodec.encode(layout), name: "x")) { error in
            XCTAssertTrue(self.isInvalid(error as? LayoutError, containing: "scale"))
        }
    }

    func testNegativeOrderIsInvalid() throws {
        var layout = sampleLayout()
        layout.apps[0].windows[0].order = -1
        XCTAssertThrowsError(try LayoutCodec.decode(LayoutCodec.encode(layout), name: "x")) { error in
            XCTAssertTrue(self.isInvalid(error as? LayoutError, containing: "negative order"))
        }
    }

    func testBundleIdOnlyAndPathOnlyAppsAreValid() throws {
        var layout = sampleLayout()
        layout.apps[0].bundlePath = nil
        XCTAssertNoThrow(try LayoutCodec.decode(LayoutCodec.encode(layout), name: "x"))
        layout.apps[0].bundlePath = "/A.app"
        layout.apps[0].bundleId = nil
        XCTAssertNoThrow(try LayoutCodec.decode(LayoutCodec.encode(layout), name: "x"))
    }

    func testAppWithNoWindowsKeepsEmptyArray() throws {
        var layout = sampleLayout()
        layout.apps[0].windows = []
        let again = try LayoutCodec.decode(LayoutCodec.encode(layout), name: "x")
        XCTAssertEqual(again.apps[0].windows, [])
    }
}
