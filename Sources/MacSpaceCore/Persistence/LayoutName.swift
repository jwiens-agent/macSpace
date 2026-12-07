import Foundation

/// A usage error for a layout name that fails validation. The CLI maps it to exit code 1.
public enum LayoutNameError: Error, Equatable {
    case invalid(String)

    public var message: String {
        switch self {
        case .invalid(let detail):
            return detail
        }
    }
}

extension LayoutNameError: LocalizedError {
    public var errorDescription: String? { message }
}

/// A validated layout name: `^[A-Za-z0-9._-]{1,100}$`, not starting with `.`.
/// ASCII only so file names stay portable; no leading dot so the file is never hidden.
public struct LayoutName: Equatable, Hashable, CustomStringConvertible {
    public static let maximumLength = 100

    public let value: String

    public init(validating raw: String) throws {
        let shown = "'\(raw)'"
        guard !raw.isEmpty else {
            throw LayoutNameError.invalid("layout name must not be empty")
        }
        // Count unicode scalars so that combining sequences cannot sneak under the limit.
        guard raw.unicodeScalars.count <= Self.maximumLength else {
            throw LayoutNameError.invalid("layout name is longer than \(Self.maximumLength) characters")
        }
        guard !raw.hasPrefix(".") else {
            throw LayoutNameError.invalid("layout name \(shown) must not start with '.'")
        }
        for scalar in raw.unicodeScalars where !Self.isAllowed(scalar) {
            throw LayoutNameError.invalid(
                "layout name \(shown) may only contain letters, digits, '.', '_' and '-' (ASCII)"
            )
        }
        self.value = raw
    }

    /// The file name used in the store.
    public var fileName: String { value + ".json" }

    public var description: String { value }

    private static func isAllowed(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.value {
        case 0x30...0x39, 0x41...0x5A, 0x61...0x7A:  // 0-9 A-Z a-z
            return true
        case 0x2E, 0x5F, 0x2D:  // . _ -
            return true
        default:
            return false
        }
    }
}
