import Foundation
import MacSpaceCore

// Test doubles for every system protocol. They are plain classes with public, mutable state so a test can
// script a scenario and then inspect what the code under test did. None of them touches the real system.

// MARK: - Displays, permissions, clock

public final class FakeDisplays: DisplayProviding {
    public var displays: [DisplayInfo]

    public init(_ displays: [DisplayInfo] = []) {
        self.displays = displays
    }

    public func currentDisplays() -> [DisplayInfo] { displays }
}

public final class FakePermissions: PermissionChecking {
    public var accessibility: Bool
    /// Automation state per target bundle id. Targets not listed report `defaultAutomation`.
    public var automation: [String: PermissionState]
    public var defaultAutomation: PermissionState

    public init(
        accessibility: Bool = true,
        automation: [String: PermissionState] = [:],
        defaultAutomation: PermissionState = .granted
    ) {
        self.accessibility = accessibility
        self.automation = automation
        self.defaultAutomation = defaultAutomation
    }

    public func accessibilityTrusted() -> Bool { accessibility }

    public func automationState(targetBundleId: String) -> PermissionState {
        automation[targetBundleId] ?? defaultAutomation
    }
}

/// A clock that only moves when `sleep` is called. `sleep` advances `now` and counts the call.
public final class FakeClock: Clock {
    public private(set) var time: Double
    /// Number of `sleep` calls so far.
    public private(set) var sleepCount = 0
    /// The argument of every `sleep` call, in order.
    public private(set) var sleeps: [Double] = []
    /// Called after every `sleep`, once `now` has advanced. Fakes use this to react to time passing.
    public var onSleep: [() -> Void] = []

    public init(start: Double = 0) {
        self.time = start
    }

    public func now() -> Double { time }

    public func sleep(_ seconds: Double) {
        sleepCount += 1
        sleeps.append(seconds)
        time += seconds
        for hook in onSleep { hook() }
    }
}

// MARK: - Window system

/// One mutating call made to a `FakeWindowSystem`, in call order.
public enum WindowOp: Equatable {
    case setPosition(WindowRef, x: Double, y: Double)
    case setSize(WindowRef, width: Double, height: Double)
    case setMinimized(WindowRef, Bool)
    case setFullScreen(WindowRef, Bool)
    case raise(WindowRef)

    public var window: WindowRef {
        switch self {
        case .setPosition(let ref, _, _): return ref
        case .setSize(let ref, _, _): return ref
        case .setMinimized(let ref, _): return ref
        case .setFullScreen(let ref, _): return ref
        case .raise(let ref): return ref
        }
    }
}

public final class FakeWindowSystem: WindowSystem {
    /// Each app's windows, front to back.
    public private(set) var windowsByPid: [Int32: [LiveWindow]] = [:]
    /// Every mutating call, in order. Failed calls are recorded too (the call was made).
    public private(set) var operations: [WindowOp] = []
    /// Global front-to-back order of window refs. `frontToBackFrames()` derives from it.
    public var zOrder: [WindowRef] = []
    /// When set, `frontToBackFrames()` returns this instead of the derived list.
    public var zOrderOverride: [ZOrderEntry]?
    /// Smallest size a window accepts. `setSize` below it is clamped, as a real app with a minimum size would.
    public var minimumSizes: [WindowRef: (width: Double, height: Double)] = [:]
    /// Windows whose `setPosition` succeeds but changes nothing.
    public var ignoresPosition: Set<WindowRef> = []
    /// Per-pid error thrown by `windows(of:)`.
    public var windowListErrors: [Int32: SystemError] = [:]

    private struct Failure {
        var error: SystemError
        var remaining: Int?  // nil = fail forever
    }
    private struct Pending {
        var pid: Int32
        var windows: [LiveWindow]
        var remaining: Int
    }
    private var failures: [WindowRef: Failure] = [:]
    private var pending: [Pending] = []
    private var nextRaw = 1

    public init(clock: FakeClock? = nil) {
        clock?.onSleep.append { [weak self] in self?.sleepElapsed() }
    }

    // MARK: Scripting

    /// Builds a window with a fresh ref. It is not on screen until `setWindows` or `scheduleAppearance`.
    public func makeWindow(
        title: String,
        frame: Rect,
        isStandard: Bool = true,
        minimized: Bool = false,
        fullScreen: Bool = false
    ) -> LiveWindow {
        defer { nextRaw += 1 }
        return LiveWindow(
            ref: WindowRef(raw: nextRaw),
            title: title,
            frame: frame,
            isStandard: isStandard,
            minimized: minimized,
            fullScreen: fullScreen
        )
    }

    /// Replaces an app's windows (front to back). New refs go to the back of the global z-order.
    public func setWindows(pid: Int32, _ windows: [LiveWindow]) {
        let old = Set((windowsByPid[pid] ?? []).map(\.ref))
        zOrder.removeAll { old.contains($0) }
        windowsByPid[pid] = windows
        zOrder.append(contentsOf: windows.map(\.ref))
    }

    /// Shows `windows` for `pid` (in front of everything else) once `afterSleeps` clock sleeps have happened.
    /// With 0 they appear immediately.
    public func scheduleAppearance(pid: Int32, windows: [LiveWindow], afterSleeps: Int) {
        if afterSleeps <= 0 {
            appear(pid: pid, windows: windows)
        } else {
            pending.append(Pending(pid: pid, windows: windows, remaining: afterSleeps))
        }
    }

    /// Makes every operation on `ref` throw `error`: forever, or for the next `times` calls only.
    public func failOperations(
        on ref: WindowRef,
        error: SystemError = .operationFailed("injected failure"),
        times: Int? = nil
    ) {
        failures[ref] = Failure(error: error, remaining: times)
    }

    public func clearFailures() {
        failures = [:]
    }

    public func clearOperations() {
        operations = []
    }

    /// Called by the fake clock after each sleep.
    public func sleepElapsed() {
        var due: [Pending] = []
        var rest: [Pending] = []
        for var item in pending {
            item.remaining -= 1
            if item.remaining <= 0 { due.append(item) } else { rest.append(item) }
        }
        pending = rest
        for item in due { appear(pid: item.pid, windows: item.windows) }
    }

    private func appear(pid: Int32, windows: [LiveWindow]) {
        windowsByPid[pid, default: []].insert(contentsOf: windows, at: 0)
        zOrder.insert(contentsOf: windows.map(\.ref), at: 0)
    }

    // MARK: WindowSystem

    public func windows(of pid: Int32) throws -> [LiveWindow] {
        if let error = windowListErrors[pid] { throw error }
        return windowsByPid[pid] ?? []
    }

    public func frontToBackFrames() -> [ZOrderEntry] {
        if let zOrderOverride { return zOrderOverride }
        var entries: [ZOrderEntry] = []
        for ref in zOrder {
            if let found = find(ref), !found.window.minimized, found.window.isStandard {
                entries.append(ZOrderEntry(pid: found.pid, frame: found.window.frame))
            }
        }
        return entries
    }

    public func frame(of window: WindowRef) throws -> Rect {
        guard let found = find(window) else { throw SystemError.windowGone(window) }
        return found.window.frame
    }

    public func setPosition(_ window: WindowRef, x: Double, y: Double) throws {
        operations.append(.setPosition(window, x: x, y: y))
        try check(window)
        if ignoresPosition.contains(window) { return }
        modify(window) {
            $0.frame.x = x
            $0.frame.y = y
        }
    }

    public func setSize(_ window: WindowRef, width: Double, height: Double) throws {
        operations.append(.setSize(window, width: width, height: height))
        try check(window)
        let minimum = minimumSizes[window]
        modify(window) {
            $0.frame.width = max(width, minimum?.width ?? width)
            $0.frame.height = max(height, minimum?.height ?? height)
        }
    }

    public func setMinimized(_ window: WindowRef, _ value: Bool) throws {
        operations.append(.setMinimized(window, value))
        try check(window)
        modify(window) { $0.minimized = value }
    }

    public func setFullScreen(_ window: WindowRef, _ value: Bool) throws {
        operations.append(.setFullScreen(window, value))
        try check(window)
        modify(window) { $0.fullScreen = value }
    }

    public func raise(_ window: WindowRef) throws {
        operations.append(.raise(window))
        try check(window)
        guard let found = find(window) else { return }
        if var list = windowsByPid[found.pid], let index = list.firstIndex(where: { $0.ref == window }) {
            list.insert(list.remove(at: index), at: 0)
            windowsByPid[found.pid] = list
        }
        zOrder.removeAll { $0 == window }
        zOrder.insert(window, at: 0)
    }

    // MARK: Helpers

    private func find(_ ref: WindowRef) -> (pid: Int32, window: LiveWindow)? {
        for (pid, list) in windowsByPid {
            if let window = list.first(where: { $0.ref == ref }) { return (pid, window) }
        }
        return nil
    }

    private func modify(_ ref: WindowRef, _ change: (inout LiveWindow) -> Void) {
        guard let found = find(ref) else { return }
        var list = windowsByPid[found.pid] ?? []
        guard let index = list.firstIndex(where: { $0.ref == ref }) else { return }
        change(&list[index])
        windowsByPid[found.pid] = list
    }

    /// Throws an injected failure for `ref`, or `.windowGone` when the window does not exist.
    private func check(_ ref: WindowRef) throws {
        if var failure = failures[ref] {
            if let remaining = failure.remaining {
                if remaining <= 1 {
                    failures[ref] = nil
                } else {
                    failure.remaining = remaining - 1
                    failures[ref] = failure
                }
            }
            throw failure.error
        }
        if find(ref) == nil { throw SystemError.windowGone(ref) }
    }
}

// MARK: - Workspace

public final class FakeWorkspace: WorkspaceProviding {
    /// An app that can be found and launched.
    public struct InstalledApp: Equatable {
        public var name: String
        public var bundleId: String?
        public var path: String
        /// Windows the app shows after launching. Each launch shows copies with fresh refs.
        public var windows: [LiveWindow]

        public init(name: String, bundleId: String?, path: String, windows: [LiveWindow] = []) {
            self.name = name
            self.bundleId = bundleId
            self.path = path
            self.windows = windows
        }
    }

    public var apps: [RunningApp]
    public var installed: [InstalledApp]
    /// Clock sleeps between `launch` and the app's windows appearing (K).
    public var launchDelaySleeps: Int
    /// Locations passed to `launch`, in order (failed launches included).
    public private(set) var launchLog: [AppLocation] = []
    /// Every `setHidden` call, in order.
    public private(set) var hiddenLog: [HiddenCall] = []
    /// Pids passed to `activate`, in order.
    public private(set) var activateLog: [Int32] = []
    /// Paths whose launch throws the given error.
    public var launchFailures: [String: SystemError] = [:]

    public struct HiddenCall: Equatable {
        public var pid: Int32
        public var hidden: Bool

        public init(pid: Int32, hidden: Bool) {
            self.pid = pid
            self.hidden = hidden
        }
    }

    private let windowSystem: FakeWindowSystem
    private var nextPid: Int32

    public init(
        windows: FakeWindowSystem,
        apps: [RunningApp] = [],
        installed: [InstalledApp] = [],
        launchDelaySleeps: Int = 0,
        firstPid: Int32 = 1000
    ) {
        self.windowSystem = windows
        self.apps = apps
        self.installed = installed
        self.launchDelaySleeps = launchDelaySleeps
        self.nextPid = firstPid
    }

    public func runningApps() -> [RunningApp] { apps }

    public func locateApp(bundleId: String?, bundlePath: String?) -> AppLocation? {
        if let bundleId, let match = installed.first(where: { $0.bundleId == bundleId }) {
            return AppLocation(path: match.path)
        }
        if let bundlePath, installed.contains(where: { $0.path == bundlePath }) {
            return AppLocation(path: bundlePath)
        }
        return nil
    }

    public func launch(_ app: AppLocation) throws -> Int32 {
        launchLog.append(app)
        if let error = launchFailures[app.path] { throw error }
        guard let entry = installed.first(where: { $0.path == app.path }) else {
            throw SystemError.launchFailed("no app at \(app.path)")
        }
        let pid = nextPid
        nextPid += 1
        apps.append(
            RunningApp(
                pid: pid,
                name: entry.name,
                bundleId: entry.bundleId,
                bundlePath: entry.path,
                hidden: false,
                isRegular: true
            )
        )
        let shown = entry.windows.map {
            windowSystem.makeWindow(
                title: $0.title,
                frame: $0.frame,
                isStandard: $0.isStandard,
                minimized: $0.minimized,
                fullScreen: $0.fullScreen
            )
        }
        windowSystem.scheduleAppearance(pid: pid, windows: shown, afterSleeps: launchDelaySleeps)
        return pid
    }

    public func setHidden(pid: Int32, _ hidden: Bool) throws {
        hiddenLog.append(HiddenCall(pid: pid, hidden: hidden))
        guard let index = apps.firstIndex(where: { $0.pid == pid }) else { throw SystemError.appNotRunning(pid) }
        apps[index].hidden = hidden
    }

    public func activate(pid: Int32) throws {
        activateLog.append(pid)
        guard apps.contains(where: { $0.pid == pid }) else { throw SystemError.appNotRunning(pid) }
    }
}

// MARK: - Bundle and convenience

/// A full set of fakes wired together: the window system listens to the clock, and the workspace shows
/// launched apps' windows through the window system.
public struct FakeSystem {
    public let clock: FakeClock
    public let displays: FakeDisplays
    public let permissions: FakePermissions
    public let windows: FakeWindowSystem
    public let workspace: FakeWorkspace

    public init(displays: [DisplayInfo] = [], accessibility: Bool = true, launchDelaySleeps: Int = 0) {
        let clock = FakeClock()
        let windows = FakeWindowSystem(clock: clock)
        self.clock = clock
        self.displays = FakeDisplays(displays)
        self.permissions = FakePermissions(accessibility: accessibility)
        self.windows = windows
        self.workspace = FakeWorkspace(windows: windows, launchDelaySleeps: launchDelaySleeps)
    }

    public var services: SystemServices {
        SystemServices(
            displays: displays,
            workspace: workspace,
            windows: windows,
            permissions: permissions,
            clock: clock
        )
    }
}

extension SystemServices {
    /// Services backed by a `FakeSystem`. Keep the `FakeSystem` to script and inspect the fakes.
    public static func fake(_ system: FakeSystem) -> SystemServices {
        system.services
    }

    /// Services backed by the given fakes. Anything left out gets a fresh fake. When `windows` is nil, the new
    /// window system listens to `clock`. A `workspace` you pass in must already be built on your window system.
    public static func fake(
        displays: FakeDisplays = FakeDisplays(),
        workspace: FakeWorkspace? = nil,
        windows: FakeWindowSystem? = nil,
        permissions: FakePermissions = FakePermissions(),
        clock: FakeClock = FakeClock()
    ) -> SystemServices {
        let windowSystem = windows ?? FakeWindowSystem(clock: clock)
        return SystemServices(
            displays: displays,
            workspace: workspace ?? FakeWorkspace(windows: windowSystem),
            windows: windowSystem,
            permissions: permissions,
            clock: clock
        )
    }
}
