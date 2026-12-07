/// How a saved app will be brought up (PLAN 4.4).
public enum AppStatus: Equatable {
    /// Already running with this pid.
    case running(pid: Int32)
    /// Not running, but installed at this location; the executor launches it.
    case launch(AppLocation)
    /// Not running and not installed.
    case notFound
}

/// What happens to one saved window (PLAN 4.4).
public enum WindowMatch: Equatable {
    /// Paired with a live window.
    case live(WindowRef, by: MatchKind)
    /// The app is not running yet; windows are matched again after it has been launched.
    case pendingLaunch
    /// No live window to place this one on (or the app was not found).
    case unmatched
}

/// One saved window with its target frame and match.
public struct WindowPlan: Equatable {
    /// Index into the saved app's `windows` array.
    public var savedIndex: Int
    public var title: String
    public var order: Int
    /// The frame mapped onto the connected displays (`DisplayMapper`).
    public var targetFrame: Rect
    public var targetDisplayName: String
    public var minimized: Bool
    public var fullScreen: Bool
    public var match: WindowMatch
    /// State of the matched live window; false when there is none.
    public var liveMinimized: Bool
    public var liveFullScreen: Bool

    public init(
        savedIndex: Int,
        title: String,
        order: Int,
        targetFrame: Rect,
        targetDisplayName: String,
        minimized: Bool,
        fullScreen: Bool,
        match: WindowMatch,
        liveMinimized: Bool = false,
        liveFullScreen: Bool = false
    ) {
        self.savedIndex = savedIndex
        self.title = title
        self.order = order
        self.targetFrame = targetFrame
        self.targetDisplayName = targetDisplayName
        self.minimized = minimized
        self.fullScreen = fullScreen
        self.match = match
        self.liveMinimized = liveMinimized
        self.liveFullScreen = liveFullScreen
    }
}

/// One saved app with its status and window plans.
public struct AppPlan: Equatable {
    public var name: String
    public var bundleId: String?
    public var bundlePath: String?
    /// Saved as hidden.
    public var hidden: Bool
    /// Hidden right now (false unless the app is running).
    public var hiddenNow: Bool
    public var status: AppStatus
    /// In saved window order (by `savedIndex`).
    public var windows: [WindowPlan]

    public init(
        name: String,
        bundleId: String?,
        bundlePath: String?,
        hidden: Bool,
        hiddenNow: Bool,
        status: AppStatus,
        windows: [WindowPlan]
    ) {
        self.name = name
        self.bundleId = bundleId
        self.bundlePath = bundlePath
        self.hidden = hidden
        self.hiddenNow = hiddenNow
        self.status = status
        self.windows = windows
    }
}

/// An app that an action applies to. `pid` is nil while the app is still to be launched.
public struct AppTarget: Equatable {
    public var name: String
    public var pid: Int32?

    public init(name: String, pid: Int32?) {
        self.name = name
        self.pid = pid
    }
}

/// A matched live window that an action applies to. `app` and `title` are for display only.
public struct WindowTarget: Equatable {
    public var ref: WindowRef
    public var app: String
    public var title: String

    public init(ref: WindowRef, app: String, title: String) {
        self.ref = ref
        self.app = app
        self.title = title
    }
}

/// One step of a restore. The executor performs exactly `RestorePlan.actions`, in order (PLAN D11).
public enum PlannedAction: Equatable {
    case launch(app: String, location: AppLocation)
    case unhide(AppTarget)
    case exitFullScreen(WindowTarget)
    case unminimize(WindowTarget)
    case place(WindowTarget, frame: Rect)
    case minimize(WindowTarget)
    case enterFullScreen(WindowTarget)
    case raise(WindowTarget)
    case hide(AppTarget)
}

/// The complete, pure description of a restore (PLAN 4.4).
public struct RestorePlan: Equatable {
    public var displayMappings: [DisplayMapping]
    public var apps: [AppPlan]
    public var actions: [PlannedAction]

    public init(displayMappings: [DisplayMapping], apps: [AppPlan], actions: [PlannedAction]) {
        self.displayMappings = displayMappings
        self.apps = apps
        self.actions = actions
    }

    /// A deterministic text listing of the plan. `restore --dry-run` prints exactly this.
    public func render() -> String {
        var lines: [String] = ["Displays:"]
        if displayMappings.isEmpty { lines.append("  (none)") }
        for m in displayMappings {
            lines.append("  \(m.saved.name) -> \(m.target.name) (\(Self.reasonText(m.reason)))")
        }

        lines.append("Apps:")
        if apps.isEmpty { lines.append("  (none)") }
        for app in apps {
            lines.append("  \(app.name): \(Self.statusText(app))")
            for w in app.windows {
                lines.append("    \(Self.windowText(w))")
            }
        }

        lines.append("Actions:")
        if actions.isEmpty { lines.append("  (none)") }
        for (i, action) in actions.enumerated() {
            lines.append("  \(i + 1). \(Self.actionText(action))")
        }
        return lines.joined(separator: "\n") + "\n"
    }

    // MARK: Text helpers

    private static func reasonText(_ reason: DisplayMappingReason) -> String {
        switch reason {
        case .sameId: return "same display"
        case .sameName: return "same name"
        case .mainFallback: return "main display fallback"
        }
    }

    private static func statusText(_ app: AppPlan) -> String {
        var text: String
        switch app.status {
        case .running(let pid): text = "running (pid \(pid))"
        case .launch(let location): text = "will launch (\(location.path))"
        case .notFound: text = "not found"
        }
        if app.hiddenNow { text += ", hidden now" }
        if app.hidden { text += ", saved hidden" }
        return text
    }

    private static func windowText(_ w: WindowPlan) -> String {
        let title = w.title.isEmpty ? "(untitled)" : "\"\(w.title)\""
        let match: String
        switch w.match {
        case .live(_, let by): match = "matched by \(by.rawValue)"
        case .pendingLaunch: match = "pending launch"
        case .unmatched: match = "unmatched"
        }
        var text = "\(title) -> \(match) -> \(rectText(w.targetFrame)) on \(w.targetDisplayName)"
        if w.minimized { text += ", minimized" }
        if w.fullScreen { text += ", full screen" }
        return text
    }

    private static func actionText(_ action: PlannedAction) -> String {
        switch action {
        case .launch(let app, let location): return "launch \(app) (\(location.path))"
        case .unhide(let app): return "unhide \(app.name)"
        case .exitFullScreen(let w): return "exit full screen \(windowName(w))"
        case .unminimize(let w): return "unminimize \(windowName(w))"
        case .place(let w, let frame): return "place \(windowName(w)) at \(rectText(frame))"
        case .minimize(let w): return "minimize \(windowName(w))"
        case .enterFullScreen(let w): return "enter full screen \(windowName(w))"
        case .raise(let w): return "raise \(windowName(w))"
        case .hide(let app): return "hide \(app.name)"
        }
    }

    private static func windowName(_ w: WindowTarget) -> String {
        "\(w.app) \(w.title.isEmpty ? "(untitled)" : "\"\(w.title)\"")"
    }

    private static func rectText(_ r: Rect) -> String {
        "\(number(r.x)),\(number(r.y)) \(number(r.width))x\(number(r.height))"
    }

    private static func number(_ value: Double) -> String {
        if value == value.rounded(), abs(value) < 1e15 { return String(Int64(value)) }
        return String(value)
    }
}
