import MacSpaceCLI
import XCTest

private final class BufferOutput: TextOutput {
    var text = ""

    func write(_ s: String) {
        text += s
    }
}

final class RunnerSmokeTests: XCTestCase {
    private func run(_ arguments: [String]) -> (code: Int32, out: String, err: String) {
        let out = BufferOutput()
        let err = BufferOutput()
        let code = CLIRunner.run(arguments, env: CLIEnvironment(stdout: out, stderr: err))
        return (code, out.text, err.text)
    }

    func testVersionExitsZeroAndPrintsVersion() {
        let result = run(["--version"])
        XCTAssertEqual(result.code, 0)
        XCTAssertEqual(result.out, "0.1.0\n")
        XCTAssertEqual(result.err, "")
    }

    func testHelpExitsZeroAndPrintsToStdout() {
        let result = run(["--help"])
        XCTAssertEqual(result.code, 0)
        XCTAssertTrue(result.out.contains("USAGE: macspace"))
        XCTAssertEqual(result.err, "")
    }

    func testUnknownOptionExitsOneNotSixtyFourAndWritesToStderr() {
        let result = run(["--bogus"])
        XCTAssertEqual(result.code, 1)
        XCTAssertTrue(result.err.contains("--bogus"))
        XCTAssertEqual(result.out, "")
    }
}
