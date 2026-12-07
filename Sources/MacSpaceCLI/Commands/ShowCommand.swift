import ArgumentParser
import MacSpaceCore

struct ShowCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "show",
        abstract: "Show what a saved layout contains."
    )

    @Argument(help: "The layout name.")
    var name: String

    func run() throws {
        let env = CLIEnvironment.current
        let layoutName = try CommandSupport.name(name)
        let layout = try CommandSupport.load(layoutName, from: env.store)
        CommandSupport.out(LayoutFormatter.show(layout, name: layoutName.value, timeZone: env.timeZone))
    }
}
