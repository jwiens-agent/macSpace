import Foundation
import MacSpaceCLI
import MacSpaceCore
import MacSpaceSystem

final class StandardStream: TextOutput {
    private let handle: FileHandle

    init(_ handle: FileHandle) {
        self.handle = handle
    }

    func write(_ s: String) {
        handle.write(Data(s.utf8))
    }
}

let layoutsDirectory = LayoutStore.defaultDirectory(
    environment: ProcessInfo.processInfo.environment,
    homeDirectory: FileManager.default.homeDirectoryForCurrentUser
)
let environment = CLIEnvironment(
    services: LiveServices.make(),
    store: LayoutStore(directory: layoutsDirectory),
    stdout: StandardStream(.standardOutput),
    stderr: StandardStream(.standardError)
)
exit(CLIRunner.run(Array(CommandLine.arguments.dropFirst()), env: environment))
