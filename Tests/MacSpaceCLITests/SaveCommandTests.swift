import MacSpaceCore
import MacSpaceTestSupport
import XCTest

/// A fake machine for the save and restore command tests: two displays, Safari with a window on each, and a
/// hidden Notes with one window.
enum CLIScene {
    static let safariPid: Int32 = 100
    static let notesPid: Int32 = 101

    static let apple = Rect(x: 100, y: 100, width: 800, height: 600)
    static let say = Rect(x: 1612, y: -100, width: 1000, height: 700)
    static let note = Rect(x: 50, y: 60, width: 500, height: 400)

    /// Saved frames by window title.
    static let frames: [String: Rect] = ["Apple": apple, "Say": say, "Todo": note]

    static func populate(_ harness: CLIHarness, safari: [String: Rect] = frames, notes: Rect = note) {
        let sys = harness.system
        sys.displays.displays = LayoutBuilder.twoDisplays().displays
        sys.workspace.apps = [
            RunningApp(
                pid: safariPid, name: "Safari", bundleId: "com.apple.Safari", bundlePath: "/Applications/Safari.app",
                hidden: false, isRegular: true),
            RunningApp(
                pid: notesPid, name: "Notes", bundleId: "com.apple.Notes", bundlePath: "/Applications/Notes.app",
                hidden: true, isRegular: true),
        ]
        sys.windows.setWindows(
            pid: safariPid,
            ["Apple", "Say"].map { sys.windows.makeWindow(title: $0, frame: safari[$0] ?? frames[$0]!) })
        sys.windows.setWindows(pid: notesPid, [sys.windows.makeWindow(title: "Todo", frame: notes)])
    }

    /// Moves every window somewhere else (new window refs, same titles).
    static func scramble(_ harness: CLIHarness) {
        let moved = Rect(x: 7, y: 9, width: 300, height: 200)
        populate(harness, safari: ["Apple": moved, "Say": moved], notes: moved)
    }

    /// The live frame of each window, by title, for every running app.
    static func liveFrames(_ harness: CLIHarness) throws -> [String: Rect] {
        var result: [String: Rect] = [:]
        for app in harness.system.workspace.apps {
            for window in try harness.system.windows.windows(of: app.pid) { result[window.title] = window.frame }
        }
        return result
    }
}

final class SaveCommandTests: XCTestCase {
    private func harness(accessibility: Bool = true) throws -> CLIHarness {
        let harness = try CLIHarness(accessibility: accessibility)
        CLIScene.populate(harness)
        return harness
    }

    // MARK: AC1: exit codes and content

    func testSaveWritesTheFileAndPrintsTheSummary() throws {
        let h = try harness()
        let result = h.run(["save", "work"])
        XCTAssertEqual(result.code, 0)
        let path = h.directory.appendingPathComponent("work.json").path
        XCTAssertEqual(result.out, "Saved layout 'work': 2 apps, 3 windows, 2 displays \u{2192} \(path)\n")
        XCTAssertEqual(result.err, "")
        XCTAssertTrue(FileManager.default.fileExists(atPath: path))
    }

    func testSavedFileDecodesAndMatchesTheFakeState() throws {
        let h = try harness()
        XCTAssertEqual(h.run(["save", "work"]).code, 0)
        let layout = try h.store.load(LayoutName(validating: "work"))
        XCTAssertEqual(layout.displays, LayoutBuilder.twoDisplays().displays)
        XCTAssertEqual(layout.capturedAt, Date(timeIntervalSince1970: 1_700_000_000))
        XCTAssertEqual(layout.apps.map(\.name), ["Safari", "Notes"])
        XCTAssertEqual(layout.apps.map(\.hidden), [false, true])
        XCTAssertEqual(layout.apps.map(\.bundleId), ["com.apple.Safari", "com.apple.Notes"])
        var saved: [String: Rect] = [:]
        for window in layout.apps.flatMap(\.windows) { saved[window.title] = window.frame }
        XCTAssertEqual(saved, CLIScene.frames)
        let say = try XCTUnwrap(layout.apps[0].windows.first { $0.title == "Say" })
        XCTAssertEqual(say.displayId, LayoutBuilder.sideDisplayId)
        XCTAssertEqual(say.relativeFrame, Rect(x: 100, y: 100, width: 1000, height: 700))
    }

    func testExistingNameWithoutForceExitsOneWithHintAndKeepsTheFile() throws {
        let h = try harness()
        let url = try h.save("work")
        let before = try Data(contentsOf: url)
        let result = h.run(["save", "work"])
        XCTAssertEqual(result.code, 1)
        XCTAssertEqual(result.out, "")
        XCTAssertTrue(result.err.contains("already exists"))
        XCTAssertTrue(result.err.contains("--force"))
        XCTAssertEqual(try Data(contentsOf: url), before)
    }

    func testForceOverwritesAnExistingLayout() throws {
        let h = try harness()
        try h.save("work")
        let result = h.run(["save", "work", "--force"])
        XCTAssertEqual(result.code, 0)
        XCTAssertTrue(result.out.hasPrefix("Saved layout 'work': 2 apps, 3 windows, 2 displays"))
        let layout = try h.store.load(LayoutName(validating: "work"))
        XCTAssertEqual(layout.apps.map(\.name), ["Safari", "Notes"])  // the sample layout had other windows
        XCTAssertEqual(layout.apps.flatMap(\.windows).count, 3)
    }

    func testInvalidNamesExitOne() throws {
        let h = try harness()
        for name in ["a/b", ".hidden", "", "x y", "caf\u{e9}"] {
            let result = h.run(["save", name])
            XCTAssertEqual(result.code, 1, name)
            XCTAssertEqual(result.out, "", name)
            XCTAssertFalse(result.err.isEmpty, name)
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath: h.directory.path))
    }

    func testMissingAccessibilityExitsTwoWithInstructionsAndWritesNothing() throws {
        let h = try harness(accessibility: false)
        let result = h.run(["save", "work"])
        XCTAssertEqual(result.code, 2)
        XCTAssertEqual(result.out, "")
        XCTAssertTrue(result.err.contains("Accessibility"))
        XCTAssertTrue(result.err.contains("System Settings"))
        XCTAssertFalse(FileManager.default.fileExists(atPath: h.directory.path))
    }

    // MARK: Failure paths

    func testAnInvalidSnapshotIsAnErrorAndNothingIsWritten() throws {
        let h = try harness()
        h.system.displays.displays = []  // PLAN section 2: displays must not be empty
        let result = h.run(["save", "work"])
        XCTAssertEqual(result.code, 1)
        XCTAssertEqual(result.out, "")
        XCTAssertTrue(result.err.contains("cannot save"))
        XCTAssertFalse(FileManager.default.fileExists(atPath: h.directory.appendingPathComponent("work.json").path))
    }

    func testAnInvalidSnapshotDoesNotTouchAnExistingLayoutOnForce() throws {
        let h = try harness()
        let url = try h.save("work")
        let before = try Data(contentsOf: url)
        h.system.displays.displays = []
        let result = h.run(["save", "work", "--force"])
        XCTAssertEqual(result.code, 1)
        XCTAssertEqual(try Data(contentsOf: url), before)
    }

    func testAnUnwritableStoreExitsOne() throws {
        let h = try harness()
        // A regular file where the layouts directory should be: creating the directory fails.
        XCTAssertTrue(FileManager.default.createFile(atPath: h.directory.path, contents: Data()))
        let result = h.run(["save", "work"])
        XCTAssertEqual(result.code, 1)
        XCTAssertEqual(result.out, "")
        XCTAssertTrue(result.err.contains("could not be written"))
    }

    func testSaveAppsWithoutWindowsAreKept() throws {
        let h = try harness()
        h.system.windows.setWindows(pid: CLIScene.notesPid, [])
        XCTAssertEqual(h.run(["save", "work"]).code, 0)
        let layout = try h.store.load(LayoutName(validating: "work"))
        XCTAssertEqual(layout.apps.map(\.name), ["Safari", "Notes"])
        XCTAssertEqual(layout.apps[1].windows.count, 0)
    }

    func testSaveHelpMentionsForce() throws {
        let result = try harness().run(["save", "--help"])
        XCTAssertEqual(result.code, 0)
        XCTAssertTrue(result.out.contains("--force"))
    }
}
