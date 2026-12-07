import ArgumentParser

// Stub. T11 replaces this file.
struct RestoreCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "restore",
        abstract: "Put the windows back as a saved layout describes."
    )

    @Argument(help: "The layout name.")
    var name: String

    @Flag(name: .customLong("dry-run"), help: "Show what would happen without changing anything.")
    var dryRun = false

    @Option(help: "Seconds to wait for launched apps to show their windows.")
    var timeout: Double = 10

    func run() throws {
        throw CLIFailure(.usage, "restore: not implemented yet")
    }
}
