import Foundation

/// Every way loading or validating a layout can fail. All of them map to exit code 3.
public enum LayoutError: Error, Equatable {
    case notFound(String)
    case unreadable(String)
    case malformedJSON(String)
    case missingSchemaVersion
    case unsupportedSchemaVersion(found: Int, supported: Int)
    case invalid(String)

    /// A user-facing description that names the problem.
    public var message: String {
        switch self {
        case .notFound(let name):
            return "layout '\(name)' not found"
        case .unreadable(let detail):
            return "layout could not be read: \(detail)"
        case .malformedJSON(let detail):
            return "layout is not valid JSON: \(detail)"
        case .missingSchemaVersion:
            return "layout has no integer schemaVersion"
        case .unsupportedSchemaVersion(let found, let supported):
            if found > supported {
                let uses = "layout uses schema version \(found)"
                return "\(uses); this macspace supports version \(supported). Upgrade macspace."
            }
            return "unknown schema version \(found)"
        case .invalid(let detail):
            return "layout is invalid: \(detail)"
        }
    }
}

extension LayoutError: LocalizedError {
    public var errorDescription: String? { message }
}

private struct VersionProbe: Decodable {
    let schemaVersion: Int?
}

public enum LayoutCodec {
    /// UTF-8 JSON, pretty-printed with sorted keys, dates as ISO 8601 UTC in whole seconds.
    public static func encode(_ layout: Layout) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        do {
            return try encoder.encode(layout)
        } catch {
            throw LayoutError.invalid("cannot encode layout: \(error)")
        }
    }

    /// Decodes and validates a layout. `name` is only used in messages.
    public static func decode(_ data: Data, name: String) throws -> Layout {
        // Stage 1: the schema version, on its own, so a newer file gets a version message.
        let object: Any
        do {
            object = try JSONSerialization.jsonObject(with: data, options: [])
        } catch {
            throw LayoutError.malformedJSON("\(name): \(error.localizedDescription)")
        }
        guard object is [String: Any] else {
            throw LayoutError.malformedJSON("\(name): top-level value is not an object")
        }
        // Decoding as Int rejects booleans, strings and fractional numbers.
        guard let version = (try? JSONDecoder().decode(VersionProbe.self, from: data))?.schemaVersion else {
            throw LayoutError.missingSchemaVersion
        }
        let supported = MacSpaceVersion.schemaVersion
        guard version == supported else {
            throw LayoutError.unsupportedSchemaVersion(found: version, supported: supported)
        }

        // Stage 2: full decode. Unknown keys are ignored (PLAN D14).
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let layout: Layout
        do {
            layout = try decoder.decode(Layout.self, from: data)
        } catch let error as DecodingError {
            throw LayoutError.invalid("\(name): \(describe(error))")
        } catch {
            throw LayoutError.invalid("\(name): \(error.localizedDescription)")
        }

        // Stage 3: semantic rules.
        try validate(layout, name: name)
        return layout
    }

    // MARK: - Helpers

    private static func describe(_ error: DecodingError) -> String {
        func path(_ context: DecodingError.Context) -> String {
            let parts = context.codingPath.map { key in
                key.intValue.map { "[\($0)]" } ?? key.stringValue
            }
            return parts.isEmpty ? "(root)" : parts.joined(separator: "/")
        }
        switch error {
        case .keyNotFound(let key, let context):
            let location = path(context)
            let suffix = location == "(root)" ? "" : " in \(location)"
            return "missing required key '\(key.stringValue)'\(suffix)"
        case .typeMismatch(_, let context), .valueNotFound(_, let context), .dataCorrupted(let context):
            return "bad value at \(path(context)): \(context.debugDescription)"
        @unknown default:
            return "\(error)"
        }
    }

    private static func validate(_ layout: Layout, name: String) throws {
        func fail(_ detail: String) -> LayoutError { .invalid("\(name): \(detail)") }
        func good(_ rect: Rect) -> Bool { rect.width > 0 && rect.height > 0 }  // false for NaN

        guard !layout.displays.isEmpty else { throw fail("displays is empty") }
        var ids = Set<String>()
        for display in layout.displays {
            guard ids.insert(display.id).inserted else { throw fail("duplicate display id '\(display.id)'") }
            guard good(display.frame) else { throw fail("display '\(display.id)' frame has zero or negative size") }
            guard good(display.visibleFrame) else {
                throw fail("display '\(display.id)' visibleFrame has zero or negative size")
            }
            guard display.scale > 0 else { throw fail("display '\(display.id)' scale must be greater than 0") }
        }
        let mainCount = layout.displays.filter { $0.isMain }.count
        guard mainCount == 1 else { throw fail("exactly one display must be main, found \(mainCount)") }

        var orders = Set<Int>()
        for app in layout.apps {
            guard app.bundleId != nil || app.bundlePath != nil else {
                throw fail("app '\(app.name)' has neither bundleId nor bundlePath")
            }
            for window in app.windows {
                guard good(window.frame) else {
                    throw fail("window of '\(app.name)' has a frame with zero or negative size")
                }
                guard good(window.relativeFrame) else {
                    throw fail("window of '\(app.name)' has a relativeFrame with zero or negative size")
                }
                guard ids.contains(window.displayId) else {
                    throw fail("window of '\(app.name)' refers to unknown display '\(window.displayId)'")
                }
                guard window.order >= 0 else { throw fail("window of '\(app.name)' has a negative order") }
                guard orders.insert(window.order).inserted else {
                    throw fail("duplicate window order \(window.order)")
                }
            }
        }
    }
}
