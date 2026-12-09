import AppKit
import MacSpaceCore

/// `NSWorkspace` adapter. The read side lives here; launching, hiding and activating arrive in T14.
public struct WorkspaceAppProvider: WorkspaceProviding {
    public init() {}

    public func runningApps() -> [RunningApp] {
        NSWorkspace.shared.runningApplications.map { app in
            RunningApp(
                pid: app.processIdentifier,
                name: app.localizedName ?? app.bundleIdentifier ?? "",
                bundleId: app.bundleIdentifier,
                bundlePath: app.bundleURL?.path,
                hidden: app.isHidden,
                isRegular: app.activationPolicy == .regular
            )
        }
    }

    public func locateApp(bundleId: String?, bundlePath: String?) -> AppLocation? {
        if let bundleId, let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleId) {
            return AppLocation(path: url.path)
        }
        if let bundlePath, FileManager.default.fileExists(atPath: bundlePath) {
            return AppLocation(path: bundlePath)
        }
        return nil
    }

    public func launch(_ app: AppLocation) throws -> Int32 {
        throw SystemError.notImplemented("launch is added in T14")
    }

    public func setHidden(pid: Int32, _ hidden: Bool) throws {
        throw SystemError.notImplemented("setHidden is added in T14")
    }

    public func activate(pid: Int32) throws {
        throw SystemError.notImplemented("activate is added in T14")
    }
}
