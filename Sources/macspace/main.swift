import Foundation
import MacSpaceCLI

final class StandardStream: TextOutput {
    private let handle: FileHandle

    init(_ handle: FileHandle) {
        self.handle = handle
    }

    func write(_ s: String) {
        handle.write(Data(s.utf8))
    }
}

let environment = CLIEnvironment(stdout: StandardStream(.standardOutput), stderr: StandardStream(.standardError))
exit(CLIRunner.run(Array(CommandLine.arguments.dropFirst()), env: environment))
