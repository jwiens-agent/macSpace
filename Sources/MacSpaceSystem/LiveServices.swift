import MacSpaceCore

/// The live implementation of every system protocol, for `main.swift`.
public enum LiveServices {
    public static func make() -> SystemServices {
        SystemServices(
            displays: ScreenDisplayProvider(),
            workspace: WorkspaceAppProvider(),
            windows: AXWindowSystem(),
            permissions: LivePermissionChecker(),
            clock: RunLoopClock()
        )
    }
}
