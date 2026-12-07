/// One problem found during a restore: an app, optionally one of its windows, and what went wrong.
public struct RestoreIssue: Equatable {
    public var app: String
    /// The saved window title. nil when the issue concerns the whole app.
    public var title: String?
    public var detail: String

    public init(app: String, title: String? = nil, detail: String) {
        self.app = app
        self.title = title
        self.detail = detail
    }
}

/// What a restore did (PLAN 4.5). `exitCode` is 0 or 4; `render()` is the summary text the CLI prints.
public struct RestoreReport: Equatable {
    /// Windows that were placed at their target position.
    public var placed: Int
    /// All saved windows in the layout.
    public var total: Int
    /// Saved windows that found no live window (app found, but too few windows appeared).
    public var unmatched: [RestoreIssue]
    /// Matched windows that could not be placed: the operation failed or the position was ignored.
    public var notPlaced: [RestoreIssue]
    /// Failures of the other operations (unhide, minimize, full screen, raise, hide, ...).
    public var failures: [RestoreIssue]
    /// Apps that are not installed, or whose launch failed.
    public var appsNotFound: [RestoreIssue]
    /// Operations that were refused for lack of permission.
    public var permissionProblems: [String]
    /// Things that differ from the plan but are not failures, such as a size the app changed itself.
    public var warnings: [String]

    public init(
        placed: Int = 0,
        total: Int = 0,
        unmatched: [RestoreIssue] = [],
        notPlaced: [RestoreIssue] = [],
        failures: [RestoreIssue] = [],
        appsNotFound: [RestoreIssue] = [],
        permissionProblems: [String] = [],
        warnings: [String] = []
    ) {
        self.placed = placed
        self.total = total
        self.unmatched = unmatched
        self.notPlaced = notPlaced
        self.failures = failures
        self.appsNotFound = appsNotFound
        self.permissionProblems = permissionProblems
        self.warnings = warnings
    }

    /// 4 when any app was not found, any window is unmatched or not placed, or any operation failed; else 0.
    /// Warnings never change the exit code.
    public var exitCode: Int32 {
        let problem =
            !unmatched.isEmpty || !notPlaced.isEmpty || !failures.isEmpty || !appsNotFound.isEmpty
            || !permissionProblems.isEmpty
        return problem ? 4 : 0
    }

    /// The summary text. Sections without entries are left out. Ends with a newline.
    public func render() -> String {
        var lines = ["Restore summary", "  Windows placed: \(placed) of \(total)"]

        func section(_ heading: String, _ entries: [String]) {
            guard !entries.isEmpty else { return }
            lines.append("  \(heading) (\(entries.count)):")
            for entry in entries { lines.append("    \(entry)") }
        }
        section("Windows not matched", unmatched.map { Self.subject($0) })
        section("Windows not placed", notPlaced.map { "\(Self.subject($0)): \($0.detail)" })
        section("Failed operations", failures.map { "\(Self.subject($0)): \($0.detail)" })
        section("Apps not found", appsNotFound.map { "\($0.app): \($0.detail)" })
        section("Permission problems", permissionProblems)
        section("Warnings", warnings)

        lines.append(exitCode == 0 ? "Result: complete" : "Result: incomplete (exit code 4)")
        return lines.joined(separator: "\n") + "\n"
    }

    /// `App "Title"`, `App (untitled)` or just `App`.
    static func subject(_ issue: RestoreIssue) -> String {
        subject(app: issue.app, title: issue.title)
    }

    static func subject(app: String, title: String?) -> String {
        guard let title = title else { return app }
        return "\(app) \(title.isEmpty ? "(untitled)" : "\"\(title)\"")"
    }

    static func sizeText(_ r: Rect) -> String {
        "\(number(r.width))x\(number(r.height))"
    }

    static func number(_ value: Double) -> String {
        if value == value.rounded(), abs(value) < 1e15 { return String(Int64(value)) }
        return String(value)
    }

    static func rectText(_ r: Rect) -> String {
        "\(number(r.x)),\(number(r.y)) \(number(r.width))x\(number(r.height))"
    }
}
