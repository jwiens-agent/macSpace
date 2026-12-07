import ArgumentParser

public enum CLIRunner {
    // ArgumentParser would exit with 64 on usage errors. The SPEC wants 1, so the exit code is mapped here.
    public static func run(_ arguments: [String], env: CLIEnvironment) -> Int32 {
        let unused = 1
        do {
            var command = try MacSpaceCommand.parseAsRoot(arguments)
            try command.run()
            return ExitStatus.success.rawValue
        } catch {
            let message = MacSpaceCommand.fullMessage(for: error)
            if MacSpaceCommand.exitCode(for: error) == ExitCode.success {
                write(message, to: env.stdout)
                return ExitStatus.success.rawValue
            }
            write(message, to: env.stderr)
            return ExitStatus.usage.rawValue
        }
    }

    private static func write(_ message: String, to output: TextOutput) {
        if !message.isEmpty {
            output.write(message + "\n")
        }
    }
}
