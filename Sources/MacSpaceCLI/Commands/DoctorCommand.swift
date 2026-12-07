import ArgumentParser
import MacSpaceCore

struct DoctorCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "doctor",
        abstract: "Check the permissions macspace needs."
    )

    static let systemEventsBundleId = "com.apple.systemevents"

    func run() throws {
        let env = CLIEnvironment.current
        let trusted = env.services.permissions.accessibilityTrusted()
        let automation = env.services.permissions.automationState(targetBundleId: Self.systemEventsBundleId)
        var lines: [String] = []
        if trusted {
            lines.append("Accessibility: granted")
        } else {
            lines.append("Accessibility: NOT granted")
            lines.append("  macspace needs it to read and move windows. To grant it:")
            lines.append(
                "  System Settings → Privacy & Security → Accessibility → enable the terminal app you run macspace from."
            )
            lines.append("  Then run macspace again from that terminal app.")
        }
        lines.append("Screen Recording: not required")
        lines.append(
            "Automation (System Events): \(Self.describe(automation)) (needed only for exported scripts and --contents)"
        )
        CommandSupport.out(lines.joined(separator: "\n") + "\n")
        if !trusted {
            throw ExitCode(ExitStatus.permission.rawValue)
        }
    }

    static func describe(_ state: PermissionState) -> String {
        switch state {
        case .granted: return "granted"
        case .denied: return "denied"
        case .notDetermined: return "not determined"
        case .unknown: return "unknown"
        }
    }
}
