import ArgumentParser
import MacSpaceCore

public enum CLIRunner {
    /// Runs one command line and returns the exit code (PLAN section 3). ArgumentParser would exit with 64 on
    /// usage errors; the SPEC wants 1, so every exit code is decided here.
    public static func run(_ arguments: [String], env: CLIEnvironment) -> Int32 {
        CLIEnvironment.withCurrent(env) {
            do {
                var command = try MacSpaceCommand.parseAsRoot(arguments)
                try command.run()
                return ExitStatus.success.rawValue
            } catch {
                return report(error, env: env)
            }
        }
    }

    /// Prints `error` (stdout for help and version, stderr otherwise) and returns its exit code.
    static func report(_ error: Error, env: CLIEnvironment) -> Int32 {
        // A command asked for a specific code (2, 3, 4): keep it. Nothing is printed; the command already did.
        if let exit = error as? ExitCode {
            return exit.rawValue
        }
        if let failure = error as? CLIFailure {
            write(failure.message, to: env.stderr)
            return failure.status.rawValue
        }
        // Store and name failures that reach here are I/O or usage problems (Q3): exit 1.
        if error is LayoutNameError || error is LayoutStoreError {
            write(message(of: error), to: env.stderr)
            return ExitStatus.usage.rawValue
        }
        // Layout content problems: exit 3.
        if let layoutError = error as? LayoutError {
            write(layoutError.message, to: env.stderr)
            return ExitStatus.layout.rawValue
        }
        let text = MacSpaceCommand.fullMessage(for: error)
        if MacSpaceCommand.exitCode(for: error) == ExitCode.success {
            write(text, to: env.stdout)
            return ExitStatus.success.rawValue
        }
        write(text, to: env.stderr)
        return ExitStatus.usage.rawValue
    }

    private static func message(of error: Error) -> String {
        if let error = error as? LayoutNameError { return error.message }
        if let error = error as? LayoutStoreError { return error.message }
        return String(describing: error)
    }

    static func write(_ message: String, to output: TextOutput) {
        if !message.isEmpty {
            output.write(message.hasSuffix("\n") ? message : message + "\n")
        }
    }
}
