/// Carries out a restore against the system (PLAN 4.5). All waiting goes through `services.clock`.
public struct RestoreExecutor {
    /// Seconds between two looks at a launched app's windows.
    static let pollInterval = 0.25
    /// Seconds to wait for a full-screen transition to show up.
    static let fullScreenTimeout = 2.0
    /// Points of difference in position (or size) that still count as equal.
    static let tolerance = 2.0

    private let services: SystemServices

    public init(services: SystemServices) {
        self.services = services
    }

    /// Restores `layout`.
    ///
    /// Returns the plan that was executed and the report. When apps had to be launched, the plan is the one made
    /// after the launch (so its apps carry the pids of the launched processes); otherwise it is the first plan.
    /// Only the actions of that plan are carried out, in order, apart from `launch`, which runs before the wait.
    public func run(layout: Layout, timeout: Double) -> (plan: RestorePlan, report: RestoreReport) {
        let run = Run(services: services)

        // 1. Plan with the current state, then launch.
        var plan = run.makePlan(layout)
        var launchFailed: [Int: String] = [:]  // app index -> reason
        var launched: [(index: Int, pid: Int32)] = []
        let launchIndexes = plan.apps.indices.filter {
            if case .launch = plan.apps[$0].status { return true }
            return false
        }
        var launchIndex = launchIndexes.makeIterator()
        for action in plan.actions {
            guard case .launch(_, let location) = action, let index = launchIndex.next() else { continue }
            do {
                let pid = try services.workspace.launch(location)
                launched.append((index: index, pid: pid))
            } catch {
                launchFailed[index] = "launch failed: \(Run.describe(error))"
                run.notePermission(error, "launch \(plan.apps[index].name)")
            }
        }

        // 2. Wait, with one overall deadline, until every launched app shows its saved number of windows.
        if !launched.isEmpty {
            let clock = services.clock
            let deadline = clock.now() + max(timeout, 0)
            func ready() -> Bool {
                launched.allSatisfy { item in
                    let wanted = plan.apps[item.index].windows.count
                    return run.standardWindowCount(pid: item.pid) >= wanted
                }
            }
            while !ready() {
                let remaining = deadline - clock.now()
                if remaining <= 0 { break }
                clock.sleep(min(Self.pollInterval, remaining))
            }
            // 3. Read the state again and plan again. A hide for a launched app now carries its pid.
            plan = run.makePlan(layout)
        }

        // 3. Execute the remaining actions.
        for action in plan.actions { run.execute(action) }

        return (plan, run.makeReport(plan: plan, launchFailed: launchFailed))
    }
}

/// The mutable state of one restore.
private final class Run {
    let services: SystemServices
    var placed = 0
    var notPlaced: [RestoreIssue] = []
    var failures: [RestoreIssue] = []
    var permissionProblems: [String] = []
    var warnings: [String] = []
    /// Which app each live window belongs to, from the last read.
    var pidOfWindow: [WindowRef: Int32] = [:]
    /// Window-list read errors of the last `makePlan`. Only the executed plan counts, so each plan replaces them.
    var readIssues: [RestoreIssue] = []

    init(services: SystemServices) {
        self.services = services
    }

    // MARK: Reading

    func makePlan(_ layout: Layout) -> RestorePlan {
        let running = services.workspace.runningApps()
        var live: [Int32: [LiveWindow]] = [:]
        pidOfWindow = [:]
        readIssues = []
        for app in running where app.isRegular && isInLayout(app, layout) {
            do {
                let windows = try services.windows.windows(of: app.pid)
                live[app.pid] = windows
                for w in windows { pidOfWindow[w.ref] = app.pid }
            } catch {
                notePermission(error, "list windows of \(app.name)")
                if savedWindowCount(app, layout) > 0 {
                    let issue = RestoreIssue(app: app.name, detail: "could not read windows: \(Self.describe(error))")
                    if !readIssues.contains(issue) { readIssues.append(issue) }
                }
            }
        }
        return RestorePlanner.plan(
            layout: layout,
            displays: services.displays.currentDisplays(),
            running: running,
            liveWindows: live,
            locate: { services.workspace.locateApp(bundleId: $0, bundlePath: $1) }
        )
    }

    /// Only apps that the layout names are read; every other app is left alone.
    private func isInLayout(_ app: RunningApp, _ layout: Layout) -> Bool {
        layout.apps.contains { saved in
            (saved.bundleId != nil && saved.bundleId == app.bundleId)
                || (saved.bundlePath != nil && saved.bundlePath == app.bundlePath)
        }
    }

    private func savedWindowCount(_ app: RunningApp, _ layout: Layout) -> Int {
        layout.apps.filter { saved in
            (saved.bundleId != nil && saved.bundleId == app.bundleId)
                || (saved.bundlePath != nil && saved.bundlePath == app.bundlePath)
        }.reduce(0) { $0 + $1.windows.count }
    }

    func standardWindowCount(pid: Int32) -> Int {
        ((try? services.windows.windows(of: pid)) ?? []).filter { $0.isStandard }.count
    }

    // MARK: Executing

    func execute(_ action: PlannedAction) {
        switch action {
        case .launch:
            break  // done before the wait
        case .unhide(let app):
            setHidden(app, false)
        case .hide(let app):
            setHidden(app, true)
        case .exitFullScreen(let w):
            setFullScreen(w, false)
        case .enterFullScreen(let w):
            setFullScreen(w, true)
        case .unminimize(let w):
            windowOperation(w, "unminimize") { try services.windows.setMinimized(w.ref, false) }
        case .minimize(let w):
            windowOperation(w, "minimize") { try services.windows.setMinimized(w.ref, true) }
        case .raise(let w):
            windowOperation(w, "raise") { try services.windows.raise(w.ref) }
        case .place(let w, let frame):
            place(w, frame)
        }
    }

    /// A pid-less target is an app that was still to be launched when the plan was made. It is never looked up by
    /// name; the plan made after the launch holds the pid.
    private func setHidden(_ app: AppTarget, _ hidden: Bool) {
        guard let pid = app.pid else { return }
        let verb = hidden ? "hide" : "unhide"
        do {
            try services.workspace.setHidden(pid: pid, hidden)
        } catch {
            failure(RestoreIssue(app: app.name, detail: "\(verb) failed: \(Self.describe(error))"), error, op: verb)
        }
    }

    private func windowOperation(_ w: WindowTarget, _ name: String, _ body: () throws -> Void) {
        do {
            try body()
        } catch {
            failure(
                RestoreIssue(app: w.app, title: w.title, detail: "\(name) failed: \(Self.describe(error))"), error,
                op: name)
        }
    }

    /// setPosition, setSize, setPosition (so a move between displays of different sizes works), then a read-back.
    /// A wrong origin gets one more try. Still wrong means not placed. A different size is only a warning.
    private func place(_ w: WindowTarget, _ frame: Rect) {
        func attempt() throws {
            try services.windows.setPosition(w.ref, x: frame.x, y: frame.y)
            try services.windows.setSize(w.ref, width: frame.width, height: frame.height)
            try services.windows.setPosition(w.ref, x: frame.x, y: frame.y)
        }
        let subject = RestoreReport.subject(app: w.app, title: w.title)
        do {
            try attempt()
            var actual = try services.windows.frame(of: w.ref)
            if !originMatches(actual, frame) {
                try attempt()
                actual = try services.windows.frame(of: w.ref)
            }
            if !originMatches(actual, frame) {
                let wanted = RestoreReport.rectText(frame)
                let found = RestoreReport.rectText(actual)
                let detail = "position ignored (wanted \(wanted), found \(found))"
                notPlaced.append(RestoreIssue(app: w.app, title: w.title, detail: detail))
                return
            }
            placed += 1
            let sizeOff =
                abs(actual.width - frame.width) > RestoreExecutor.tolerance
                || abs(actual.height - frame.height) > RestoreExecutor.tolerance
            if sizeOff {
                let now = RestoreReport.sizeText(actual)
                let wanted = RestoreReport.sizeText(frame)
                warnings.append("\(subject): size is \(now), wanted \(wanted)")
            }
        } catch {
            notPlaced.append(RestoreIssue(app: w.app, title: w.title, detail: Self.describe(error)))
            notePermission(error, "place \(subject)")
        }
    }

    private func originMatches(_ actual: Rect, _ wanted: Rect) -> Bool {
        abs(actual.x - wanted.x) <= RestoreExecutor.tolerance && abs(actual.y - wanted.y) <= RestoreExecutor.tolerance
    }

    /// Sets the state, then polls the app's windows for up to 2 s until the window shows it.
    private func setFullScreen(_ w: WindowTarget, _ value: Bool) {
        let name = value ? "enter full screen" : "exit full screen"
        do {
            try services.windows.setFullScreen(w.ref, value)
        } catch {
            failure(
                RestoreIssue(app: w.app, title: w.title, detail: "\(name) failed: \(Self.describe(error))"), error,
                op: name)
            return
        }
        guard let pid = pidOfWindow[w.ref] else { return }
        let clock = services.clock
        let deadline = clock.now() + RestoreExecutor.fullScreenTimeout
        var lastReadError: Error?
        func reached() -> Bool {
            do {
                let list = try services.windows.windows(of: pid)
                lastReadError = nil
                return list.first(where: { $0.ref == w.ref })?.fullScreen == value
            } catch {
                lastReadError = error
                return false
            }
        }
        while !reached() {
            let remaining = deadline - clock.now()
            if remaining <= 0 {
                if let error = lastReadError {
                    let named = "\(name) not confirmed: could not read windows: \(Self.describe(error))"
                    let issue = RestoreIssue(app: w.app, title: w.title, detail: named)
                    failure(issue, error, op: "read windows for \(name)")
                } else {
                    let detail = "\(name) did not take effect within 2 seconds"
                    failures.append(RestoreIssue(app: w.app, title: w.title, detail: detail))
                }
                return
            }
            clock.sleep(min(RestoreExecutor.pollInterval, remaining))
        }
    }

    // MARK: Recording

    private func failure(_ issue: RestoreIssue, _ error: Error, op: String) {
        failures.append(issue)
        notePermission(error, "\(op) \(RestoreReport.subject(issue))")
    }

    func notePermission(_ error: Error, _ what: String) {
        guard let e = error as? SystemError, e == .permissionDenied else { return }
        let text = "\(what): permission denied (check Accessibility)"
        if !permissionProblems.contains(text) { permissionProblems.append(text) }
    }

    static func describe(_ error: Error) -> String {
        guard let e = error as? SystemError else { return "\(error)" }
        switch e {
        case .permissionDenied: return "permission denied"
        case .appNotRunning(let pid): return "app is not running (pid \(pid))"
        case .windowGone: return "the window is gone"
        case .operationFailed(let message): return message
        case .launchFailed(let message): return message
        case .notImplemented(let message): return "not implemented: \(message)"
        }
    }

    // MARK: Report

    func makeReport(plan: RestorePlan, launchFailed: [Int: String]) -> RestoreReport {
        var unmatched: [RestoreIssue] = []
        var notFound: [RestoreIssue] = []
        var total = 0
        for (index, app) in plan.apps.enumerated() {
            total += app.windows.count
            if let reason = launchFailed[index] {
                notFound.append(RestoreIssue(app: app.name, detail: reason))
                continue
            }
            if case .notFound = app.status {
                notFound.append(RestoreIssue(app: app.name, detail: "not installed"))
                continue
            }
            for w in app.windows {
                if case .live = w.match { continue }
                unmatched.append(RestoreIssue(app: app.name, title: w.title, detail: "no matching window"))
            }
        }
        return RestoreReport(
            placed: placed,
            total: total,
            unmatched: unmatched,
            notPlaced: notPlaced,
            failures: readIssues + failures,
            appsNotFound: notFound,
            permissionProblems: permissionProblems,
            warnings: warnings
        )
    }
}
