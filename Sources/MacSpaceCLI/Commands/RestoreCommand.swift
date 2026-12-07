import ArgumentParser
import Foundation
import MacSpaceCore

struct RestoreCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "restore",
        abstract: "Put the windows back as a saved layout describes."
    )

    @Argument(help: "The layout name.")
    var name: String

    @Flag(name: .customLong("dry-run"), help: "Show what would happen without changing anything.")
    var dryRun = false

    // Read as text so that `-1` reaches our own check (exit 1) instead of being taken for an option.
    @Option(
        parsing: .unconditional,
        help: "Seconds to wait for launched apps to show their windows (a number above 0)."
    )
    var timeout: String = "20"

    func run() throws {
        let env = CLIEnvironment.current
        // Usage errors first (exit 1), then permission (exit 2), then the layout (exit 3).
        let layoutName = try CommandSupport.name(name)
        let seconds = try Self.parseTimeout(timeout)
        try CommandSupport.requireAccessibility(env.services)
        let layout = try CommandSupport.load(layoutName, from: env.store)

        if dryRun {
            // Read-only: the plan the executor would start from, printed and nothing else.
            CommandSupport.out(Self.dryRunPlan(layout, services: env.services).render())
            return
        }

        let (_, report) = RestoreExecutor(services: env.services).run(layout: layout, timeout: seconds)
        CommandSupport.out(report.render())
        if report.exitCode != 0 {
            throw ExitCode(report.exitCode)
        }
    }

    /// A finite number above 0. Anything else is a usage error.
    static func parseTimeout(_ text: String) throws -> Double {
        guard let value = Double(text.trimmingCharacters(in: .whitespaces)), value.isFinite, value > 0 else {
            throw CLIFailure(.usage, "--timeout must be a number greater than 0 (got '\(text)')")
        }
        return value
    }

    /// The plan for the current state, built with reads only. It reads the machine the way the executor does
    /// (only apps named in the layout have their windows read), so dry-run shows what `restore` plans first.
    static func dryRunPlan(_ layout: Layout, services: SystemServices) -> RestorePlan {
        let running = services.workspace.runningApps()
        var live: [Int32: [LiveWindow]] = [:]
        for app in running where app.isRegular && isInLayout(app, layout) {
            live[app.pid] = (try? services.windows.windows(of: app.pid)) ?? []
        }
        return RestorePlanner.plan(
            layout: layout,
            displays: services.displays.currentDisplays(),
            running: running,
            liveWindows: live,
            locate: { services.workspace.locateApp(bundleId: $0, bundlePath: $1) }
        )
    }

    private static func isInLayout(_ app: RunningApp, _ layout: Layout) -> Bool {
        layout.apps.contains { saved in
            (saved.bundleId != nil && saved.bundleId == app.bundleId)
                || (saved.bundlePath != nil && saved.bundlePath == app.bundlePath)
        }
    }
}
