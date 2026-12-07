import ArgumentParser

// Stub. T12 replaces this file.
struct ExportCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "export",
        abstract: "Turn a saved layout into a standalone script."
    )

    @Argument(help: "The layout name.")
    var name: String

    @Option(help: "The script format: zsh or applescript.")
    var format: String = "zsh"

    @Option(help: "Write the script to this file instead of stdout.")
    var output: String?

    func run() throws {
        throw CLIFailure(.usage, "export: not implemented yet")
    }
}
