import ArgumentParser
import MacSpaceCore

public struct MacSpaceCommand: ParsableCommand {
    public static let configuration = CommandConfiguration(
        commandName: "macspace",
        abstract: "Save, restore and export macOS window layouts.",
        version: MacSpaceVersion.current,
        subcommands: [
            SaveCommand.self,
            RestoreCommand.self,
            ListCommand.self,
            ShowCommand.self,
            DeleteCommand.self,
            ExportCommand.self,
            DoctorCommand.self,
        ]
    )

    public init() {}
}
