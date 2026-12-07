import MacSpaceCore
import MacSpaceTestSupport
import XCTest

final class DeleteDoctorCommandTests: XCTestCase {
    // MARK: delete

    func testDeleteExistingExitsZeroAndRemovesTheFile() throws {
        let harness = try CLIHarness()
        let file = try harness.save("work")
        XCTAssertTrue(FileManager.default.fileExists(atPath: file.path))
        let result = harness.run(["delete", "work"])
        XCTAssertEqual(result.code, 0)
        XCTAssertEqual(result.out, "Deleted layout 'work'.\n")
        XCTAssertEqual(result.err, "")
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))
    }

    func testDeleteLeavesOtherLayoutsAlone() throws {
        let harness = try CLIHarness()
        try harness.save("work")
        let other = try harness.save("home")
        XCTAssertEqual(harness.run(["delete", "work"]).code, 0)
        XCTAssertTrue(FileManager.default.fileExists(atPath: other.path))
    }

    func testDeleteMissingExitsThree() throws {
        let result = try CLIHarness().run(["delete", "missing"])
        XCTAssertEqual(result.code, 3)
        XCTAssertEqual(result.out, "")
        XCTAssertEqual(result.err, "layout 'missing' not found\n")
    }

    func testDeleteTwiceSecondTimeExitsThree() throws {
        let harness = try CLIHarness()
        try harness.save("work")
        XCTAssertEqual(harness.run(["delete", "work"]).code, 0)
        XCTAssertEqual(harness.run(["delete", "work"]).code, 3)
    }

    func testDeleteRemovalFailureIsAnIOErrorExitOneNotThree() throws {
        let harness = try CLIHarness()
        let file = try harness.save("work")
        // A read-only directory makes removeItem fail while the file still exists and loads fine.
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: harness.directory.path)
        try XCTSkipIf(
            FileManager.default.isDeletableFile(atPath: file.path),
            "the file is deletable anyway (running as root?)"
        )
        let result = harness.run(["delete", "work"])
        XCTAssertEqual(result.code, 1)
        XCTAssertEqual(result.out, "")
        XCTAssertTrue(result.err.contains("work"), result.err)
        XCTAssertTrue(FileManager.default.fileExists(atPath: file.path))
    }

    // MARK: doctor

    func testDoctorWithAccessibilityDeniedExitsTwoWithInstructionsOnStdout() throws {
        let result = try CLIHarness(accessibility: false).run(["doctor"])
        XCTAssertEqual(result.code, 2)
        XCTAssertEqual(result.err, "")
        XCTAssertTrue(result.out.contains("Accessibility: NOT granted"))
        XCTAssertTrue(result.out.contains("System Settings → Privacy & Security → Accessibility"))
        XCTAssertTrue(result.out.contains("terminal app you run macspace from"))
        XCTAssertTrue(result.out.contains("Screen Recording: not required"))
    }

    func testDoctorWithAccessibilityGrantedExitsZeroAndMatchesGoldenText() throws {
        let harness = try CLIHarness(accessibility: true)
        harness.system.permissions.defaultAutomation = .granted
        let result = harness.run(["doctor"])
        XCTAssertEqual(result.code, 0)
        XCTAssertEqual(result.err, "")
        XCTAssertEqual(
            result.out,
            """
            Accessibility: granted
            Screen Recording: not required
            Automation (System Events): granted (needed only for exported scripts and --contents)

            """
        )
    }

    func testDoctorPrintsTheAutomationStateForEachPermissionState() throws {
        let expected: [(PermissionState, String)] = [
            (.granted, "granted"),
            (.denied, "denied"),
            (.notDetermined, "not determined"),
            (.unknown, "unknown"),
        ]
        for (state, text) in expected {
            let harness = try CLIHarness(accessibility: true)
            harness.system.permissions.automation["com.apple.systemevents"] = state
            let result = harness.run(["doctor"])
            XCTAssertEqual(result.code, 0, text)
            XCTAssertTrue(
                result.out.contains(
                    "Automation (System Events): \(text) (needed only for exported scripts and --contents)"
                ),
                result.out
            )
        }
    }

    func testDoctorAutomationStateIsPrintedWhenAccessibilityIsDeniedToo() throws {
        let harness = try CLIHarness(accessibility: false)
        harness.system.permissions.automation["com.apple.systemevents"] = .denied
        let result = harness.run(["doctor"])
        XCTAssertEqual(result.code, 2)
        XCTAssertTrue(result.out.contains("Automation (System Events): denied"))
    }
}
