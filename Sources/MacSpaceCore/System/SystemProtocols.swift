import Foundation

/// An opaque handle issued by a `WindowSystem`. The raw value has no meaning outside the system that issued it.
public struct WindowRef: Hashable {
    public let raw: Int

    public init(raw: Int) {
        self.raw = raw
    }
}

/// One window as currently seen on screen. Frames are global top-left points (PLAN D5).
public struct LiveWindow: Equatable {
    public var ref: WindowRef
    public var title: String
    public var frame: Rect
    public var isStandard: Bool
    public var minimized: Bool
    public var fullScreen: Bool

    public init(
        ref: WindowRef,
        title: String,
        frame: Rect,
        isStandard: Bool,
        minimized: Bool,
        fullScreen: Bool
    ) {
        self.ref = ref
        self.title = title
        self.frame = frame
        self.isStandard = isStandard
        self.minimized = minimized
        self.fullScreen = fullScreen
    }
}

public struct RunningApp: Equatable {
    public var pid: Int32
    public var name: String
    public var bundleId: String?
    public var bundlePath: String?
    public var hidden: Bool
    public var isRegular: Bool

    public init(
        pid: Int32,
        name: String,
        bundleId: String?,
        bundlePath: String?,
        hidden: Bool,
        isRegular: Bool
    ) {
        self.pid = pid
        self.name = name
        self.bundleId = bundleId
        self.bundlePath = bundlePath
        self.hidden = hidden
        self.isRegular = isRegular
    }
}

public struct AppLocation: Equatable {
    public var path: String

    public init(path: String) {
        self.path = path
    }
}

/// One entry of the on-screen window list, front to back.
public struct ZOrderEntry: Equatable {
    public var pid: Int32
    public var frame: Rect

    public init(pid: Int32, frame: Rect) {
        self.pid = pid
        self.frame = frame
    }
}

public protocol DisplayProviding {
    func currentDisplays() -> [DisplayInfo]
}

public protocol WorkspaceProviding {
    func runningApps() -> [RunningApp]
    /// Looks the app up by bundle id first, then by path if it exists.
    func locateApp(bundleId: String?, bundlePath: String?) -> AppLocation?
    /// Launches the app and returns its pid. Does not activate it.
    func launch(_ app: AppLocation) throws -> Int32
    func setHidden(pid: Int32, _ hidden: Bool) throws
    func activate(pid: Int32) throws
}

public protocol WindowSystem {
    /// The app's windows, front to back.
    func windows(of pid: Int32) throws -> [LiveWindow]
    /// On-screen, layer 0 windows of all apps, front to back.
    func frontToBackFrames() -> [ZOrderEntry]
    func frame(of window: WindowRef) throws -> Rect
    func setPosition(_ window: WindowRef, x: Double, y: Double) throws
    func setSize(_ window: WindowRef, width: Double, height: Double) throws
    func setMinimized(_ window: WindowRef, _ value: Bool) throws
    func setFullScreen(_ window: WindowRef, _ value: Bool) throws
    func raise(_ window: WindowRef) throws
}

public enum PermissionState: String {
    case granted
    case denied
    case notDetermined
    case unknown
}

public protocol PermissionChecking {
    /// Never prompts.
    func accessibilityTrusted() -> Bool
    /// Never prompts.
    func automationState(targetBundleId: String) -> PermissionState
}

public protocol Clock {
    /// Monotonic seconds.
    func now() -> Double
    func sleep(_ seconds: Double)
}

public enum SystemError: Error, Equatable {
    case permissionDenied
    case appNotRunning(Int32)
    case windowGone(WindowRef)
    case operationFailed(String)
    case launchFailed(String)
    case notImplemented(String)
}

public struct SystemServices {
    public var displays: DisplayProviding
    public var workspace: WorkspaceProviding
    public var windows: WindowSystem
    public var permissions: PermissionChecking
    public var clock: Clock

    public init(
        displays: DisplayProviding,
        workspace: WorkspaceProviding,
        windows: WindowSystem,
        permissions: PermissionChecking,
        clock: Clock
    ) {
        self.displays = displays
        self.workspace = workspace
        self.windows = windows
        self.permissions = permissions
        self.clock = clock
    }

    /// Placeholder used by `main.swift` until the live services exist (T13): no displays, no apps,
    /// Accessibility not trusted, and every operation that can throw throws `.notImplemented`.
    public static let unavailable = SystemServices(
        displays: UnavailableSystem(),
        workspace: UnavailableSystem(),
        windows: UnavailableSystem(),
        permissions: UnavailableSystem(),
        clock: UnavailableSystem()
    )
}

private struct UnavailableSystem: DisplayProviding, WorkspaceProviding, WindowSystem, PermissionChecking, Clock {
    private func unavailable(_ what: String) -> SystemError {
        .notImplemented("\(what) is not available yet")
    }

    func currentDisplays() -> [DisplayInfo] { [] }

    func runningApps() -> [RunningApp] { [] }
    func locateApp(bundleId: String?, bundlePath: String?) -> AppLocation? { nil }
    func launch(_ app: AppLocation) throws -> Int32 { throw unavailable("launch") }
    func setHidden(pid: Int32, _ hidden: Bool) throws { throw unavailable("setHidden") }
    func activate(pid: Int32) throws { throw unavailable("activate") }

    func windows(of pid: Int32) throws -> [LiveWindow] { throw unavailable("windows(of:)") }
    func frontToBackFrames() -> [ZOrderEntry] { [] }
    func frame(of window: WindowRef) throws -> Rect { throw unavailable("frame(of:)") }
    func setPosition(_ window: WindowRef, x: Double, y: Double) throws { throw unavailable("setPosition") }
    func setSize(_ window: WindowRef, width: Double, height: Double) throws { throw unavailable("setSize") }
    func setMinimized(_ window: WindowRef, _ value: Bool) throws { throw unavailable("setMinimized") }
    func setFullScreen(_ window: WindowRef, _ value: Bool) throws { throw unavailable("setFullScreen") }
    func raise(_ window: WindowRef) throws { throw unavailable("raise") }

    func accessibilityTrusted() -> Bool { false }
    func automationState(targetBundleId: String) -> PermissionState { .unknown }

    func now() -> Double { ProcessInfo.processInfo.systemUptime }
    func sleep(_ seconds: Double) { Thread.sleep(forTimeInterval: seconds) }
}
