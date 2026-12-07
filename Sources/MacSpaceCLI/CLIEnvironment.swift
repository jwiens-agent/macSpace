import Foundation
import MacSpaceCore

public protocol TextOutput: AnyObject {
    func write(_ s: String)
}

public enum ExitStatus: Int32 {
    case success = 0
    case usage = 1
    case permission = 2
    case layout = 3
    case partial = 4
}

/// A command failure with an explicit exit status. An empty message prints nothing.
public struct CLIFailure: Error, Equatable {
    public var status: ExitStatus
    public var message: String

    public init(_ status: ExitStatus, _ message: String) {
        self.status = status
        self.message = message
    }
}

/// Everything a command needs from the outside world. Tests build one from fakes and a temp-directory store.
public struct CLIEnvironment {
    public var services: SystemServices
    public var store: LayoutStore
    public var stdout: TextOutput
    public var stderr: TextOutput
    public var now: () -> Date
    public var version: String
    /// Used to show captured dates. Defaults to the local time zone; tests pin it.
    public var timeZone: TimeZone

    public init(
        services: SystemServices,
        store: LayoutStore,
        stdout: TextOutput,
        stderr: TextOutput,
        now: @escaping () -> Date = { Date() },
        version: String = MacSpaceVersion.current,
        timeZone: TimeZone = .current
    ) {
        self.services = services
        self.store = store
        self.stdout = stdout
        self.stderr = stderr
        self.now = now
        self.version = version
        self.timeZone = timeZone
    }

    private static var active: CLIEnvironment?

    /// The environment of the `CLIRunner.run` call in progress. Commands read it; only the runner sets it.
    public static var current: CLIEnvironment {
        guard let active else {
            preconditionFailure("CLIEnvironment.current read outside CLIRunner.run")
        }
        return active
    }

    /// Runs `body` with `env` as the current environment, then restores the previous one.
    static func withCurrent<T>(_ env: CLIEnvironment, _ body: () -> T) -> T {
        let previous = active
        active = env
        defer { active = previous }
        return body()
    }
}

/// Collects output in memory. Used by tests.
public final class BufferOutput: TextOutput {
    public private(set) var text = ""

    public init() {}

    public func write(_ s: String) {
        text += s
    }
}
