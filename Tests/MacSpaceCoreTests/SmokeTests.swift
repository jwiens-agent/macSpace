import MacSpaceCore
import XCTest

final class SmokeTests: XCTestCase {
    func testVersionConstants() {
        XCTAssertEqual(MacSpaceVersion.current, "0.1.0")
        XCTAssertEqual(MacSpaceVersion.schemaVersion, 1)
    }
}
