import MacSpaceCore
import MacSpaceTestSupport
import XCTest

final class ExportCommandTests: XCTestCase {
    private func harness() throws -> CLIHarness {
        let harness = try CLIHarness()
        try harness.save("work")
        return harness
    }

    private func exported(_ harness: CLIHarness, _ format: ExportFormat, name: String = "work") throws -> String {
        let layout = try harness.store.load(LayoutName(validating: name))
        return ScriptExporter.generate(layout: layout, name: name, format: format)
    }

    func testDefaultFormatIsZshOnStdout() throws {
        let harness = try harness()
        let result = harness.run(["export", "work"])
        XCTAssertEqual(result.code, 0)
        XCTAssertEqual(result.out, try exported(harness, .zsh))
        XCTAssertTrue(result.out.hasPrefix("#!/bin/zsh\n"))
        XCTAssertEqual(result.err, "")
    }

    func testExplicitZshFormat() throws {
        let harness = try harness()
        let result = harness.run(["export", "work", "--format", "zsh"])
        XCTAssertEqual(result.code, 0)
        XCTAssertEqual(result.out, try exported(harness, .zsh))
    }

    func testAppleScriptFormatOnStdout() throws {
        let harness = try harness()
        let result = harness.run(["export", "work", "--format", "applescript"])
        XCTAssertEqual(result.code, 0)
        XCTAssertEqual(result.out, try exported(harness, .applescript))
        XCTAssertFalse(result.out.hasPrefix("#!"))
        XCTAssertEqual(result.err, "")
    }

    func testOutputWritesExecutableZshFileAndPrintsWrote() throws {
        let harness = try harness()
        let path = harness.directory.appendingPathComponent("work.zsh").path
        let result = harness.run(["export", "work", "--output", path])
        XCTAssertEqual(result.code, 0)
        XCTAssertEqual(result.out, "Wrote \(path)\n")
        XCTAssertEqual(result.err, "")
        XCTAssertEqual(try String(contentsOfFile: path, encoding: .utf8), try exported(harness, .zsh))
        let attributes = try FileManager.default.attributesOfItem(atPath: path)
        XCTAssertEqual((attributes[.posixPermissions] as? NSNumber)?.intValue, 0o755)
    }

    func testOutputOverwritesAnExistingFileAndMakesItExecutable() throws {
        let harness = try harness()
        let path = harness.directory.appendingPathComponent("old.zsh").path
        try FileManager.default.createDirectory(at: harness.directory, withIntermediateDirectories: true)
        try "old".write(toFile: path, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: path)
        let result = harness.run(["export", "work", "--output", path])
        XCTAssertEqual(result.code, 0)
        XCTAssertEqual(try String(contentsOfFile: path, encoding: .utf8), try exported(harness, .zsh))
        let attributes = try FileManager.default.attributesOfItem(atPath: path)
        XCTAssertEqual((attributes[.posixPermissions] as? NSNumber)?.intValue, 0o755)
    }

    func testOutputWithAppleScriptFormatWritesTheFile() throws {
        let harness = try harness()
        let path = harness.directory.appendingPathComponent("work.applescript").path
        let result = harness.run(["export", "work", "--format", "applescript", "--output", path])
        XCTAssertEqual(result.code, 0)
        XCTAssertEqual(result.out, "Wrote \(path)\n")
        XCTAssertEqual(try String(contentsOfFile: path, encoding: .utf8), try exported(harness, .applescript))
    }

    func testUnknownFormatIsUsageErrorAndWritesNothing() throws {
        let harness = try harness()
        let path = harness.directory.appendingPathComponent("never.sh").path
        let result = harness.run(["export", "work", "--format", "bash", "--output", path])
        XCTAssertEqual(result.code, 1)
        XCTAssertEqual(result.out, "")
        XCTAssertTrue(result.err.contains("unknown format 'bash'"), result.err)
        XCTAssertFalse(FileManager.default.fileExists(atPath: path))
    }

    func testUnknownFormatIsCheckedBeforeTheLayoutIsLoaded() throws {
        let result = try CLIHarness().run(["export", "missing", "--format", "bash"])
        XCTAssertEqual(result.code, 1)
    }

    func testMissingLayoutExitsThree() throws {
        let result = try harness().run(["export", "missing"])
        XCTAssertEqual(result.code, 3)
        XCTAssertEqual(result.out, "")
        XCTAssertTrue(result.err.contains("missing"), result.err)
    }

    func testNewerSchemaExitsThreeWithUpgradeMessageAndLayoutName() throws {
        let harness = try harness()
        try harness.writeSchemaVersion(2, as: "newer")
        let result = harness.run(["export", "newer"])
        XCTAssertEqual(result.code, 3)
        XCTAssertEqual(result.out, "")
        XCTAssertTrue(result.err.hasPrefix("layout 'newer': "), result.err)
        XCTAssertTrue(result.err.contains("Upgrade macspace."), result.err)
    }

    func testMalformedLayoutExitsThree() throws {
        let harness = try harness()
        try harness.writeRaw("broken", "{ not json")
        let result = harness.run(["export", "broken"])
        XCTAssertEqual(result.code, 3)
        XCTAssertEqual(result.out, "")
    }

    func testInvalidNameExitsOne() throws {
        let result = try harness().run(["export", "a/b"])
        XCTAssertEqual(result.code, 1)
        XCTAssertEqual(result.out, "")
    }

    func testUnwritableOutputExitsOne() throws {
        let harness = try harness()
        let path = harness.directory.appendingPathComponent("no-such-dir/out.zsh").path
        let result = harness.run(["export", "work", "--output", path])
        XCTAssertEqual(result.code, 1)
        XCTAssertEqual(result.out, "")
        XCTAssertTrue(result.err.contains("cannot write"), result.err)
    }

    func testExportNeedsNoAccessibilityPermission() throws {
        let harness = try CLIHarness(accessibility: false)
        try harness.save("work")
        XCTAssertEqual(harness.run(["export", "work"]).code, 0)
    }
}
