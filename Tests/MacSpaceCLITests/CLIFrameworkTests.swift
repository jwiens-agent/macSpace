import ArgumentParser
import MacSpaceCore
import XCTest

@testable import MacSpaceCLI

final class CLIFrameworkTests: XCTestCase {
    private static let subcommands = ["save", "restore", "list", "show", "delete", "export", "doctor"]

    func testVersionExitsZeroAndPrintsVersionToStdout() throws {
        let result = try CLIHarness().run(["--version"])
        XCTAssertEqual(result.code, 0)
        XCTAssertEqual(result.out, "0.1.0\n")
        XCTAssertEqual(result.err, "")
    }

    func testRootHelpExitsZeroAndListsAllSevenSubcommands() throws {
        let result = try CLIHarness().run(["--help"])
        XCTAssertEqual(result.code, 0)
        XCTAssertTrue(result.out.contains("USAGE: macspace"))
        for name in Self.subcommands {
            XCTAssertTrue(result.out.contains(name), "root help should list \(name)")
        }
        XCTAssertEqual(result.err, "")
    }

    func testHelpOfEachSubcommandExitsZeroAndPrintsToStdout() throws {
        let harness = try CLIHarness()
        for name in Self.subcommands {
            let result = harness.run([name, "--help"])
            XCTAssertEqual(result.code, 0, name)
            XCTAssertTrue(result.out.contains("USAGE: macspace \(name)"), name)
            XCTAssertEqual(result.err, "", name)
        }
    }

    func testUnknownSubcommandExitsOneWithMessageOnStderr() throws {
        let result = try CLIHarness().run(["frobnicate"])
        XCTAssertEqual(result.code, 1)
        XCTAssertEqual(result.out, "")
        XCTAssertFalse(result.err.isEmpty)
    }

    func testUnknownOptionExitsOneNotSixtyFour() throws {
        let result = try CLIHarness().run(["list", "--bogus"])
        XCTAssertEqual(result.code, 1)
        XCTAssertEqual(result.out, "")
        XCTAssertTrue(result.err.contains("--bogus"))
    }

    func testMissingArgumentExitsOne() throws {
        let result = try CLIHarness().run(["show"])
        XCTAssertEqual(result.code, 1)
        XCTAssertEqual(result.out, "")
        XCTAssertFalse(result.err.isEmpty)
    }

    func testInvalidNameExitsOneForShowAndDelete() throws {
        let harness = try CLIHarness()
        for command in ["show", "delete"] {
            let result = harness.run([command, "a/b"])
            XCTAssertEqual(result.code, 1, command)
            XCTAssertEqual(result.out, "", command)
            XCTAssertTrue(result.err.contains("a/b"), command)
        }
    }

    func testStubCommandsExitOneAndSayNotImplementedOnStderr() throws {
        let harness = try CLIHarness()
        for arguments in [["save", "x"], ["restore", "x"], ["export", "x"]] {
            let result = harness.run(arguments)
            XCTAssertEqual(result.code, 1, arguments.joined(separator: " "))
            XCTAssertEqual(result.out, "")
            XCTAssertTrue(result.err.contains("not implemented yet"))
        }
    }

    // MARK: exit-code mapping (each code through the runner's error handling)

    private func report(_ error: Error) throws -> CLIResult {
        let harness = try CLIHarness()
        let code = CLIRunner.report(error, env: harness.environment)
        return CLIResult(code: code, out: harness.stdout.text, err: harness.stderr.text)
    }

    func testExitCodeErrorsKeepTheirCode() throws {
        for code: Int32 in [0, 1, 2, 3, 4] {
            let result = try report(ExitCode(code))
            XCTAssertEqual(result.code, code)
            XCTAssertEqual(result.out, "")
            XCTAssertEqual(result.err, "")
        }
    }

    func testFailureKeepsItsStatusAndPrintsToStderr() throws {
        let statuses: [ExitStatus] = [.usage, .permission, .layout, .partial]
        for status in statuses {
            let result = try report(CLIFailure(status, "boom"))
            XCTAssertEqual(result.code, status.rawValue)
            XCTAssertEqual(result.out, "")
            XCTAssertEqual(result.err, "boom\n")
        }
    }

    func testStoreAndNameErrorsExitOne() throws {
        let name = try LayoutName(validating: "work")
        let errors: [Error] = [
            LayoutStoreError.alreadyExists(name),
            LayoutStoreError.writeFailed("disk full"),
            LayoutNameError.invalid("bad name"),
        ]
        for error in errors {
            let result = try report(error)
            XCTAssertEqual(result.code, 1)
            XCTAssertEqual(result.out, "")
            XCTAssertFalse(result.err.isEmpty)
        }
        XCTAssertTrue(try report(errors[0]).err.contains("--force"))
        XCTAssertTrue(try report(errors[1]).err.contains("disk full"))
    }

    func testLayoutErrorsExitThree() throws {
        let errors: [LayoutError] = [
            .notFound("x"),
            .unreadable("x"),
            .malformedJSON("x"),
            .missingSchemaVersion,
            .unsupportedSchemaVersion(found: 2, supported: 1),
            .invalid("x"),
        ]
        for error in errors {
            let result = try report(error)
            XCTAssertEqual(result.code, 3, "\(error)")
            XCTAssertEqual(result.out, "")
            XCTAssertEqual(result.err, error.message + "\n")
        }
    }

    func testExitStatusRawValuesMatchTheSpec() {
        XCTAssertEqual(ExitStatus.success.rawValue, 0)
        XCTAssertEqual(ExitStatus.usage.rawValue, 1)
        XCTAssertEqual(ExitStatus.permission.rawValue, 2)
        XCTAssertEqual(ExitStatus.layout.rawValue, 3)
        XCTAssertEqual(ExitStatus.partial.rawValue, 4)
    }
}
