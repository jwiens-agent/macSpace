import Foundation
import MacSpaceCLI
import MacSpaceCore
import MacSpaceTestSupport
import XCTest

/// One CLI run's result.
struct CLIResult {
    var code: Int32
    var out: String
    var err: String
}

/// A temp-directory store, a set of fakes and buffered output. Nothing here touches the real system.
final class CLIHarness {
    let directory: URL
    let store: LayoutStore
    let system: FakeSystem
    let stdout = BufferOutput()
    let stderr = BufferOutput()

    init(accessibility: Bool = true) throws {
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("macspace-cli-tests-\(UUID().uuidString)", isDirectory: true)
        store = LayoutStore(directory: directory)
        system = FakeSystem(accessibility: accessibility)
    }

    deinit {
        // Make a directory a test made read-only removable again.
        try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: directory.path)
        try? FileManager.default.removeItem(at: directory)
    }

    var environment: CLIEnvironment {
        CLIEnvironment(
            services: system.services,
            store: store,
            stdout: stdout,
            stderr: stderr,
            now: { Date(timeIntervalSince1970: 1_700_000_000) },
            timeZone: TimeZone(identifier: "UTC")!
        )
    }

    func run(_ arguments: [String]) -> CLIResult {
        let before = (stdout.text, stderr.text)
        let code = CLIRunner.run(arguments, env: environment)
        return CLIResult(
            code: code,
            out: String(stdout.text.dropFirst(before.0.count)),
            err: String(stderr.text.dropFirst(before.1.count))
        )
    }

    /// Writes a valid layout into the store.
    @discardableResult
    func save(_ name: String, _ builder: LayoutBuilder = CLIHarness.sampleBuilder) throws -> URL {
        try store.save(builder.build(), as: LayoutName(validating: name))
        return directory.appendingPathComponent("\(name).json")
    }

    /// Writes raw bytes as a layout file.
    func writeRaw(_ name: String, _ text: String) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data(text.utf8).write(to: directory.appendingPathComponent("\(name).json"))
    }

    /// A valid layout with `schemaVersion` raised to `version`.
    func writeSchemaVersion(_ version: Int, as name: String) throws {
        let data = try CLIHarness.sampleBuilder.encoded()
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        object["schemaVersion"] = version
        let changed = try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])
        try writeRaw(name, String(decoding: changed, as: UTF8.self))
    }

    /// Two displays, two apps, two windows (one minimized, one with a quote in the title).
    static var sampleBuilder: LayoutBuilder {
        LayoutBuilder.twoDisplays()
            .app(
                "Safari",
                bundleId: "com.apple.Safari",
                windows: [
                    LayoutBuilder.window("Apple", x: 100, y: 100, width: 800, height: 600, order: 0),
                    LayoutBuilder.window(
                        "Say \"hi\"",
                        x: 1612,
                        y: -100,
                        width: 1000,
                        height: 700,
                        displayId: LayoutBuilder.sideDisplayId,
                        displayOrigin: (1512, -200),
                        minimized: true,
                        order: 1
                    ),
                ]
            )
            .app("Notes", bundleId: "com.apple.Notes", hidden: true)
    }
}
