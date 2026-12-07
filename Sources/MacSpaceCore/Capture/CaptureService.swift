import Foundation

/// Reads the current state through `SystemServices` and assembles a `Layout`.
public struct CaptureService {
    private let services: SystemServices
    private let now: () -> Date

    public init(services: SystemServices, now: @escaping () -> Date = Date.init) {
        self.services = services
        self.now = now
    }

    /// Throws `SystemError.permissionDenied` when Accessibility is not trusted. A failing `windows(of:)` for one
    /// app is skipped: the app is kept, with no windows.
    public func capture() throws -> Layout {
        guard services.permissions.accessibilityTrusted() else { throw SystemError.permissionDenied }
        let displays = services.displays.currentDisplays()
        let apps: [(RunningApp, [LiveWindow])] = services.workspace.runningApps().map { app in
            guard app.isRegular else { return (app, []) }
            return (app, (try? services.windows.windows(of: app.pid)) ?? [])
        }
        return LayoutAssembler.assemble(
            displays: displays,
            apps: apps,
            zOrder: services.windows.frontToBackFrames(),
            capturedAt: now(),
            version: MacSpaceVersion.current
        )
    }
}
