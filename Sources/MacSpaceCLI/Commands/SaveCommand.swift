import ArgumentParser

// Stub. T11 replaces this file.
struct SaveCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "save",
        abstract: "Save the current window layout under a name."
    )

    @Argument(help: "The layout name.")
    var name: String

    @Flag(help: "Overwrite an existing layout with the same name.")
    var force = false

    func run() throws {
        throw CLIFailure(.usage, "save: not implemented yet")
    }
}
