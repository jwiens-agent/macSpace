import Foundation
import MacSpaceCLI
import MacSpaceCore

final class StandardStream: TextOutput {
    private let handle: FileHandle

    init(_ handle: FileHandle) {
        self.handle = handle
    }

    func write(_ s: String) {
        handle.write(Data(s.utf8))
    }
}

// T13 replaces `.unavailable` with the live services.
let layoutsDirectory = LayoutStore.defaultDirectory(
    environment: ProcessInfo.processInfo.environment,
    homeDirectory: FileManager.default.homeDirectoryForCurrentUser
)
let environment = CLIEnvironment(
    services: .unavailable,
    store: LayoutStore(directory: layoutsDirectory),
    stdout: StandardStream(.standardOutput),
    stderr: StandardStream(.standardError)
)
exit(CLIRunner.run(Array(CommandLine.arguments.dropFirst()), env: environment))
