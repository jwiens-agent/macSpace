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

// Placeholder: T10 adds services, the layout store and the clock.
public struct CLIEnvironment {
    public var stdout: TextOutput
    public var stderr: TextOutput
    public var version: String

    public init(stdout: TextOutput, stderr: TextOutput, version: String = MacSpaceVersion.current) {
        self.stdout = stdout
        self.stderr = stderr
        self.version = version
    }
}
