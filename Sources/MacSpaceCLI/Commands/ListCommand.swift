import ArgumentParser
import MacSpaceCore

struct ListCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "list",
        abstract: "List the saved layouts."
    )

    func run() throws {
        let env = CLIEnvironment.current
        CommandSupport.out(LayoutFormatter.list(env.store.list(), timeZone: env.timeZone))
    }
}
