import MacSpaceCore

/// Helpers shared by the commands.
enum CommandSupport {
    /// Writes to the current stdout.
    static func out(_ s: String) {
        CLIEnvironment.current.stdout.write(s)
    }

    /// Validates a layout name. An invalid name is a usage error (exit 1).
    static func name(_ raw: String) throws -> LayoutName {
        do {
            return try LayoutName(validating: raw)
        } catch let error as LayoutNameError {
            throw CLIFailure(.usage, error.message)
        }
    }

    /// Loads a named layout. Every failure is a layout problem (exit 3). Version errors name the layout, because
    /// `LayoutError` itself does not (PR #4 note).
    static func load(_ name: LayoutName, from store: LayoutStore) throws -> Layout {
        do {
            return try store.load(name)
        } catch let error as LayoutError {
            switch error {
            case .missingSchemaVersion, .unsupportedSchemaVersion:
                throw CLIFailure(.layout, "layout '\(name.value)': \(error.message)")
            default:
                throw CLIFailure(.layout, error.message)
            }
        }
    }
}
