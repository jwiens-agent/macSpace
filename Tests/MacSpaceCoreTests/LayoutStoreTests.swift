import Foundation
import MacSpaceCore
import XCTest

final class LayoutStoreTests: XCTestCase {
    private var root: URL!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("macspace-store-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
    }

    private func name(_ raw: String) throws -> LayoutName { try LayoutName(validating: raw) }

    private func makeLayout(apps: Int = 1, windowsPerApp: Int = 1, at seconds: TimeInterval = 1_700_000_000) -> Layout {
        let frame = Rect(x: 0, y: 0, width: 1000, height: 800)
        let display = DisplayInfo(id: "d1", name: "Main", isMain: true, frame: frame, visibleFrame: frame, scale: 2)
        var order = 0
        var entries: [AppEntry] = []
        for index in 0..<apps {
            var windows: [WindowEntry] = []
            for _ in 0..<windowsPerApp {
                windows.append(
                    WindowEntry(
                        title: "w\(order)",
                        frame: Rect(x: 10, y: 10, width: 300, height: 200),
                        displayId: "d1",
                        relativeFrame: Rect(x: 10, y: 10, width: 300, height: 200),
                        minimized: false,
                        fullScreen: false,
                        order: order
                    )
                )
                order += 1
            }
            entries.append(
                AppEntry(
                    name: "App\(index)",
                    bundleId: "com.example.app\(index)",
                    bundlePath: nil,
                    hidden: false,
                    windows: windows
                )
            )
        }
        return Layout(capturedAt: Date(timeIntervalSince1970: seconds), displays: [display], apps: entries)
    }

    // MARK: AC2

    func testSaveExistsLoadRoundTrip() throws {
        let store = LayoutStore(directory: root)
        let layout = makeLayout(apps: 2, windowsPerApp: 2)
        XCTAssertFalse(store.exists(try name("work")))
        try store.save(layout, as: try name("work"))
        XCTAssertTrue(store.exists(try name("work")))
        XCTAssertEqual(try store.load(try name("work")), layout)
        XCTAssertTrue(FileManager.default.fileExists(atPath: root.appendingPathComponent("work.json").path))
    }

    func testSaveCreatesMissingDirectoryWithIntermediates() throws {
        let nested = root.appendingPathComponent("a/b/c", isDirectory: true)
        let store = LayoutStore(directory: nested)
        try store.save(makeLayout(), as: try name("x"))
        XCTAssertTrue(store.exists(try name("x")))
    }

    func testSaveWithoutOverwriteThrowsAlreadyExistsAndLeavesFileUnchanged() throws {
        let store = LayoutStore(directory: root)
        let file = root.appendingPathComponent("work.json")
        try store.save(makeLayout(apps: 1), as: try name("work"))
        let before = try Data(contentsOf: file)
        let work = try name("work")
        XCTAssertThrowsError(try store.save(makeLayout(apps: 3), as: work)) {
            XCTAssertEqual($0 as? LayoutStoreError, .alreadyExists(work))
        }
        XCTAssertEqual(try Data(contentsOf: file), before)
    }

    func testSaveWithOverwriteReplacesFile() throws {
        let store = LayoutStore(directory: root)
        let file = root.appendingPathComponent("work.json")
        try store.save(makeLayout(apps: 1), as: try name("work"))
        let before = try Data(contentsOf: file)
        let replacement = makeLayout(apps: 3)
        try store.save(replacement, as: try name("work"), overwrite: true)
        XCTAssertNotEqual(try Data(contentsOf: file), before)
        XCTAssertEqual(try store.load(try name("work")), replacement)
    }

    func testDeleteThenLoadIsNotFound() throws {
        let store = LayoutStore(directory: root)
        try store.save(makeLayout(), as: try name("work"))
        try store.delete(try name("work"))
        XCTAssertFalse(store.exists(try name("work")))
        XCTAssertThrowsError(try store.load(try name("work"))) {
            XCTAssertEqual($0 as? LayoutError, .notFound("work"))
        }
    }

    func testDeleteMissingThrowsNotFound() throws {
        let store = LayoutStore(directory: root)
        XCTAssertThrowsError(try store.delete(try name("nope"))) {
            XCTAssertEqual($0 as? LayoutError, .notFound("nope"))
        }
    }

    func testLoadSurfacesCodecErrorsUnchanged() throws {
        let store = LayoutStore(directory: root)
        try Data("not json".utf8).write(to: root.appendingPathComponent("bad.json"))
        try Data(#"{"schemaVersion": 2}"#.utf8).write(to: root.appendingPathComponent("newer.json"))
        try Data("{}".utf8).write(to: root.appendingPathComponent("nover.json"))
        XCTAssertThrowsError(try store.load(try name("bad"))) {
            guard case .malformedJSON? = $0 as? LayoutError else { return XCTFail("got \($0)") }
        }
        XCTAssertThrowsError(try store.load(try name("newer"))) {
            XCTAssertEqual($0 as? LayoutError, .unsupportedSchemaVersion(found: 2, supported: 1))
        }
        XCTAssertThrowsError(try store.load(try name("nover"))) {
            XCTAssertEqual($0 as? LayoutError, .missingSchemaVersion)
        }
    }

    func testSavePropagatesCodecInvalidAndWritesNothing() throws {
        let store = LayoutStore(directory: root)
        var layout = makeLayout()
        layout.apps[0].windows[0].frame = Rect(x: 0, y: 0, width: .nan, height: 10)  // JSONEncoder rejects NaN
        XCTAssertThrowsError(try store.save(layout, as: try name("bad"))) {
            guard case .invalid? = $0 as? LayoutError else { return XCTFail("got \($0)") }
        }
        XCTAssertFalse(store.exists(try name("bad")))
    }

    func testExistsIsFalseForDirectoryWithJsonName() throws {
        let store = LayoutStore(directory: root)
        let folder = root.appendingPathComponent("dir.json", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        XCTAssertFalse(store.exists(try name("dir")))
        XCTAssertTrue(store.list().isEmpty)
    }

    // MARK: AC3

    func testListReturnsSortedListingsWithInvalidCarryingItsError() throws {
        let store = LayoutStore(directory: root)
        try store.save(makeLayout(apps: 2, windowsPerApp: 3, at: 1_700_000_000), as: try name("zeta"))
        try store.save(makeLayout(apps: 1, windowsPerApp: 1, at: 1_600_000_000), as: try name("alpha"))
        try Data("not json".utf8).write(to: root.appendingPathComponent("middle.json"))
        try Data("ignore me".utf8).write(to: root.appendingPathComponent("notes.txt"))

        let listings = store.list()
        XCTAssertEqual(listings.map(\.name), ["alpha", "middle", "zeta"])
        let first = LayoutSummary(capturedAt: Date(timeIntervalSince1970: 1_600_000_000), appCount: 1, windowCount: 1)
        XCTAssertEqual(listings[0].result, .success(first))
        guard case .failure(.malformedJSON) = listings[1].result else {
            return XCTFail("expected malformedJSON, got \(listings[1].result)")
        }
        let last = LayoutSummary(capturedAt: Date(timeIntervalSince1970: 1_700_000_000), appCount: 2, windowCount: 6)
        XCTAssertEqual(listings[2].result, .success(last))
    }

    func testListOfEmptyDirectoryIsEmpty() {
        XCTAssertEqual(LayoutStore(directory: root).list(), [])
    }

    func testListOfMissingDirectoryIsEmpty() {
        let missing = root.appendingPathComponent("does-not-exist", isDirectory: true)
        XCTAssertEqual(LayoutStore(directory: missing).list(), [])
    }

    // MARK: AC4

    func testDefaultDirectoryUnderHome() {
        let home = URL(fileURLWithPath: "/Users/someone", isDirectory: true)
        let url = LayoutStore.defaultDirectory(environment: [:], homeDirectory: home)
        XCTAssertEqual(url.path, "/Users/someone/Library/Application Support/macSpace/layouts")
    }

    func testDefaultDirectoryHonorsEnvironment() {
        let home = URL(fileURLWithPath: "/Users/someone", isDirectory: true)
        let url = LayoutStore.defaultDirectory(environment: ["MACSPACE_LAYOUTS_DIR": "/tmp/l"], homeDirectory: home)
        XCTAssertEqual(url.path, "/tmp/l")
    }

    func testDefaultDirectoryIgnoresEmptyEnvironmentValue() {
        let home = URL(fileURLWithPath: "/Users/someone", isDirectory: true)
        let url = LayoutStore.defaultDirectory(environment: ["MACSPACE_LAYOUTS_DIR": ""], homeDirectory: home)
        XCTAssertEqual(url.path, "/Users/someone/Library/Application Support/macSpace/layouts")
    }
}
