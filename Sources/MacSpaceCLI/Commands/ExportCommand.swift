import ArgumentParser
import Foundation
import MacSpaceCore

struct ExportCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "export",
        abstract: "Turn a saved layout into a standalone script.",
        discussion: """
            The script uses only zsh, open and osascript. It places windows at the saved absolute frames, so it \
            does no display remapping. The limitations are listed in a comment at the top of the script.
            """
    )

    @Argument(help: "The layout name.")
    var name: String

    @Option(help: "The script format: zsh or applescript.")
    var format: String = "zsh"

    @Option(help: "Write the script to this file instead of stdout.")
    var output: String?

    func run() throws {
        let env = CLIEnvironment.current
        guard let scriptFormat = ExportFormat(rawValue: format) else {
            throw CLIFailure(.usage, "unknown format '\(format)'; use zsh or applescript")
        }
        let layoutName = try CommandSupport.name(name)
        let layout = try CommandSupport.load(layoutName, from: env.store)
        let script = ScriptExporter.generate(layout: layout, name: layoutName.value, format: scriptFormat)
        guard let output else {
            CommandSupport.out(script)
            return
        }
        try write(script, to: output, executable: scriptFormat == .zsh)
        CommandSupport.out("Wrote \(output)\n")
    }

    private func write(_ script: String, to path: String, executable: Bool) throws {
        do {
            let url = URL(fileURLWithPath: path)
            try Data(script.utf8).write(to: url, options: .atomic)
            if executable {
                try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
            }
        } catch {
            throw CLIFailure(.usage, "cannot write '\(path)': \(error.localizedDescription)")
        }
    }
}
