import ArgumentParser
import Foundation
import MacSpaceCore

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
        let env = CLIEnvironment.current
        // Usage errors first (exit 1), then permission (exit 2), then the store and the system.
        let layoutName = try CommandSupport.name(name)
        try CommandSupport.requireAccessibility(env.services)
        if !force && env.store.exists(layoutName) {
            throw CLIFailure(.usage, LayoutStoreError.alreadyExists(layoutName).message)
        }

        let layout: Layout
        do {
            layout = try CaptureService(services: env.services, now: env.now).capture()
        } catch SystemError.permissionDenied {
            throw CommandSupport.permissionFailure
        } catch {
            throw CLIFailure(.usage, "cannot read the current window state: \(error)")
        }

        // Never write a layout the codec would refuse to read back (PR #9 note).
        do {
            let data = try LayoutCodec.encode(layout)
            _ = try LayoutCodec.decode(data, name: layoutName.value)
        } catch let error as LayoutError {
            throw CLIFailure(.usage, "cannot save: the captured window state is not a valid layout: \(error.message)")
        }

        try env.store.save(layout, as: layoutName, overwrite: force)

        let windows = layout.apps.reduce(0) { $0 + $1.windows.count }
        let path = env.store.directory.appendingPathComponent(layoutName.fileName).path
        CommandSupport.out(
            "Saved layout '\(layoutName.value)': \(layout.apps.count) apps, \(windows) windows, "
                + "\(layout.displays.count) displays \u{2192} \(path)\n"
        )
    }
}

/// Permission handling shared by `save` and `restore`.
extension CommandSupport {
    static let permissionFailure = CLIFailure(
        .permission,
        """
        Accessibility permission is missing. macspace needs it to read and move windows.
        System Settings → Privacy & Security → Accessibility → enable the terminal app you run macspace from.
        Run `macspace doctor` to check.
        """
    )

    /// Exit 2 when Accessibility is not granted.
    static func requireAccessibility(_ services: SystemServices) throws {
        if !services.permissions.accessibilityTrusted() { throw permissionFailure }
    }
}
