/// Builds the restore plan from a layout and the current state of the machine (PLAN 4.4). Pure: no system calls.
public enum RestorePlanner {
    /// - Parameters:
    ///   - layout: the saved layout.
    ///   - displays: the connected displays.
    ///   - running: the running apps; only regular apps are considered.
    ///   - liveWindows: the live windows of each running app, by pid. A missing pid means no windows.
    ///   - locate: finds an installed app by bundle id, then by path.
    public static func plan(
        layout: Layout,
        displays: [DisplayInfo],
        running: [RunningApp],
        liveWindows: [Int32: [LiveWindow]],
        locate: (_ bundleId: String?, _ bundlePath: String?) -> AppLocation?
    ) -> RestorePlan {
        let mappings = layout.displays.map { DisplayMapper.target(for: $0, among: displays) }
        let regular = running.filter { $0.isRegular }

        var apps: [AppPlan] = []
        // Matched windows, for the window actions: (app index, index in that app's `windows`, target).
        var matched: [(app: Int, window: Int, target: WindowTarget)] = []

        for (appIndex, saved) in layout.apps.enumerated() {
            let status: AppStatus
            var runningApp: RunningApp?
            if let app = findRunning(saved, in: regular) {
                runningApp = app
                status = .running(pid: app.pid)
            } else if let location = locate(saved.bundleId, saved.bundlePath) {
                status = .launch(location)
            } else {
                status = .notFound
            }

            var result: WindowMatchResult?
            var live: [WindowRef: LiveWindow] = [:]
            if let app = runningApp {
                let windows = liveWindows[app.pid] ?? []
                for w in windows { live[w.ref] = w }
                result = WindowMatcher.match(saved: saved.windows, live: windows)
            }
            var pairs: [Int: WindowPair] = [:]
            for pair in result?.pairs ?? [] { pairs[pair.savedIndex] = pair }

            var windowPlans: [WindowPlan] = []
            for (i, window) in saved.windows.enumerated() {
                let windowMapping = Self.mapping(for: window.displayId, in: mappings)
                let target: Rect
                let displayName: String
                if let m = windowMapping {
                    target = DisplayMapper.mapFrame(window.frame, from: m.saved, to: m.target)
                    displayName = m.target.name
                } else {
                    target = window.frame
                    displayName = window.displayId
                }
                let match: WindowMatch
                var liveMinimized = false
                var liveFullScreen = false
                switch status {
                case .running:
                    if let pair = pairs[i] {
                        match = .live(pair.live.ref, by: pair.by)
                        liveMinimized = pair.live.minimized
                        liveFullScreen = pair.live.fullScreen
                    } else {
                        match = .unmatched
                    }
                case .launch: match = .pendingLaunch
                case .notFound: match = .unmatched
                }
                windowPlans.append(
                    WindowPlan(
                        savedIndex: i,
                        title: window.title,
                        order: window.order,
                        targetFrame: target,
                        targetDisplayName: displayName,
                        minimized: window.minimized,
                        fullScreen: window.fullScreen,
                        match: match,
                        liveMinimized: liveMinimized,
                        liveFullScreen: liveFullScreen
                    ))
                if case .live(let ref, _) = match {
                    matched.append(
                        (appIndex, windowPlans.count - 1, WindowTarget(ref: ref, app: saved.name, title: window.title)))
                }
            }

            apps.append(
                AppPlan(
                    name: saved.name,
                    bundleId: saved.bundleId,
                    bundlePath: saved.bundlePath,
                    hidden: saved.hidden,
                    hiddenNow: runningApp?.hidden ?? false,
                    status: status,
                    windows: windowPlans
                ))
        }

        let actions = buildActions(apps: apps, matched: matched)
        return RestorePlan(displayMappings: mappings, apps: apps, actions: actions)
    }

    // MARK: Actions (PLAN 4.4, steps 1-7)

    private static func buildActions(
        apps: [AppPlan],
        matched: [(app: Int, window: Int, target: WindowTarget)]
    ) -> [PlannedAction] {
        var actions: [PlannedAction] = []

        // 1. Launch.
        for app in apps {
            if case .launch(let location) = app.status {
                actions.append(.launch(app: app.name, location: location))
            }
        }

        // 2. Unhide running apps that are hidden now and have matched windows.
        var unhidden = Set<Int>()
        for (i, app) in apps.enumerated() {
            guard case .running(let pid) = app.status, app.hiddenNow else { continue }
            if matched.contains(where: { $0.app == i }) {
                actions.append(.unhide(AppTarget(name: app.name, pid: pid)))
                unhidden.insert(i)
            }
        }

        // Back to front: the highest saved order first. Ties keep layout order.
        let backToFront = matched.enumerated().sorted { a, b in
            let oa = apps[a.element.app].windows[a.element.window].order
            let ob = apps[b.element.app].windows[b.element.window].order
            return oa != ob ? oa > ob : a.offset < b.offset
        }.map { $0.element }

        // 3. Leave full screen, unminimize and place.
        for m in backToFront {
            let w = apps[m.app].windows[m.window]
            if w.liveFullScreen { actions.append(.exitFullScreen(m.target)) }
            if w.liveMinimized { actions.append(.unminimize(m.target)) }
            actions.append(.place(m.target, frame: w.targetFrame))
        }

        // 4. Minimize.
        for m in backToFront where apps[m.app].windows[m.window].minimized {
            actions.append(.minimize(m.target))
        }

        // 5. Enter full screen.
        for m in backToFront where apps[m.app].windows[m.window].fullScreen {
            actions.append(.enterFullScreen(m.target))
        }

        // 6. Raise windows that are neither minimized nor full screen.
        for m in backToFront {
            let w = apps[m.app].windows[m.window]
            if !w.minimized && !w.fullScreen { actions.append(.raise(m.target)) }
        }

        // 7. Hide apps saved hidden, then unhide apps saved visible that are hidden now.
        for app in apps where app.hidden {
            switch app.status {
            case .running(let pid): actions.append(.hide(AppTarget(name: app.name, pid: pid)))
            case .launch: actions.append(.hide(AppTarget(name: app.name, pid: nil)))
            case .notFound: break
            }
        }
        for (i, app) in apps.enumerated() where !app.hidden && app.hiddenNow && !unhidden.contains(i) {
            if case .running(let pid) = app.status {
                actions.append(.unhide(AppTarget(name: app.name, pid: pid)))
            }
        }
        return actions
    }

    // MARK: Lookups

    /// By bundle id first, then by bundle path. The first instance wins.
    private static func findRunning(_ saved: AppEntry, in running: [RunningApp]) -> RunningApp? {
        if let id = saved.bundleId, let app = running.first(where: { $0.bundleId == id }) {
            return app
        }
        if let path = saved.bundlePath, let app = running.first(where: { $0.bundlePath == path }) {
            return app
        }
        return nil
    }

    /// The mapping of the window's saved display; the main (else first) saved display if the id is unknown.
    private static func mapping(for displayId: String, in mappings: [DisplayMapping]) -> DisplayMapping? {
        mappings.first(where: { $0.saved.id == displayId })
            ?? mappings.first(where: { $0.saved.isMain })
            ?? mappings.first
    }
}
