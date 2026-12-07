import ArgumentParser
import MacSpaceCore

struct DeleteCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "delete",
        abstract: "Delete a saved layout."
    )

    @Argument(help: "The layout name.")
    var name: String

    func run() throws {
        let env = CLIEnvironment.current
        let layoutName = try CommandSupport.name(name)
        do {
            try env.store.delete(layoutName)
        } catch LayoutError.notFound(let missing) {
            throw CLIFailure(.layout, LayoutError.notFound(missing).message)
        } catch let error as LayoutError {
            // The store reports a failed removal as `unreadable`. That is an I/O error, not a bad layout (exit 1).
            throw CLIFailure(.usage, error.message)
        }
        CommandSupport.out("Deleted layout '\(layoutName.value)'.\n")
    }
}
