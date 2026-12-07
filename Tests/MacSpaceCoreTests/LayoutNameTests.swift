import MacSpaceCore
import XCTest

final class LayoutNameTests: XCTestCase {
    func testValidNamesAreAccepted() throws {
        for raw in ["work", "Work-2.v1_final", String(repeating: "a", count: 100), "a", "x.json", "-dash", "_u"] {
            XCTAssertEqual(try LayoutName(validating: raw).value, raw)
        }
    }

    func testInvalidNamesAreRejected() {
        let invalid = [
            "", String(repeating: "a", count: 101), "a/b", "../x", ".hidden", "a b", "é", "~", "a\\b",
            "a\nb", "a\u{0}b", "名前", "a:b", "a*b", "..",
        ]
        for raw in invalid {
            XCTAssertThrowsError(try LayoutName(validating: raw), "expected \(raw.debugDescription) to be invalid") {
                XCTAssertTrue($0 is LayoutNameError)
            }
        }
    }

    func testErrorMessagesAreNonEmpty() {
        XCTAssertThrowsError(try LayoutName(validating: "")) {
            XCTAssertFalse(($0 as? LayoutNameError)?.message.isEmpty ?? true)
        }
    }

    func testFileNameAddsJsonExtension() throws {
        XCTAssertEqual(try LayoutName(validating: "work").fileName, "work.json")
        XCTAssertEqual(try LayoutName(validating: "work").description, "work")
    }

    func testNamesAreHashableAndEqual() throws {
        XCTAssertEqual(try LayoutName(validating: "a"), try LayoutName(validating: "a"))
        XCTAssertNotEqual(try LayoutName(validating: "a"), try LayoutName(validating: "b"))
    }
}
