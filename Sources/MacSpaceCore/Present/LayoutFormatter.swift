import Foundation

/// Plain-text output of `list` and `show`. Pure, so the text is unit-testable.
public enum LayoutFormatter {
    // MARK: list

    public static func list(_ listings: [LayoutListing], timeZone: TimeZone = .current) -> String {
        if listings.isEmpty {
            return "No layouts saved.\n"
        }
        let captureHeader = "CAPTURED"
        let nameWidth = max("NAME".count, listings.map { $0.name.count }.max() ?? 0)
        let appsWidth = "APPS".count
        let windowsWidth = "WINDOWS".count
        var lines = [
            row(
                [
                    pad("NAME", nameWidth),
                    pad(captureHeader, dateWidth),
                    padLeft("APPS", appsWidth),
                    padLeft("WINDOWS", windowsWidth),
                ]
            )
        ]
        for listing in listings {
            switch listing.result {
            case .success(let summary):
                lines.append(
                    row(
                        [
                            pad(listing.name, nameWidth),
                            pad(formatDate(summary.capturedAt, timeZone: timeZone), dateWidth),
                            padLeft(String(summary.appCount), appsWidth),
                            padLeft(String(summary.windowCount), windowsWidth),
                        ]
                    )
                )
            case .failure(let error):
                let reason = oneLine(error.message)
                lines.append("\(pad(listing.name, nameWidth))  (invalid: \(reason))")
            }
        }
        return lines.joined(separator: "\n") + "\n"
    }

    // MARK: show

    public static func show(_ layout: Layout, name: String, timeZone: TimeZone = .current) -> String {
        var lines: [String] = []
        lines.append("Layout '\(name)'")
        lines.append("  Captured: \(formatDate(layout.capturedAt, timeZone: timeZone))")
        lines.append("  macspace: \(layout.macspaceVersion)")
        lines.append("  Schema: \(layout.schemaVersion)")
        lines.append("")
        lines.append("Displays (\(layout.displays.count)):")
        for display in layout.displays {
            let main = display.isMain ? " (main)" : ""
            lines.append("  \(display.name) [\(shortId(display.id))]\(main)")
            lines.append("    frame: \(describe(display.frame))")
            lines.append("    visible frame: \(describe(display.visibleFrame))")
            lines.append("    scale: \(number(display.scale))")
        }
        lines.append("")
        lines.append("Apps (\(layout.apps.count)):")
        for app in layout.apps {
            let bundle = app.bundleId ?? "no bundle id"
            let hidden = app.hidden ? " [hidden]" : ""
            lines.append("  \(app.name) (\(bundle))\(hidden)")
            if app.windows.isEmpty {
                lines.append("    (no windows)")
            }
            for window in app.windows {
                let display = layout.displays.first { $0.id == window.displayId }?.name ?? "unknown display"
                var flags = ""
                if window.minimized { flags += " [minimized]" }
                if window.fullScreen { flags += " [full screen]" }
                lines.append(
                    "    \(window.order). \(quote(window.title)) \(describe(window.frame)) on \(display)\(flags)"
                )
            }
        }
        return lines.joined(separator: "\n") + "\n"
    }

    // MARK: helpers

    /// `yyyy-MM-dd HH:mm` is 16 characters.
    private static let dateWidth = 16

    static func formatDate(_ date: Date, timeZone: TimeZone) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = timeZone
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        return formatter.string(from: date)
    }

    /// The first 8 characters of a display id.
    static func shortId(_ id: String) -> String {
        String(id.prefix(8))
    }

    /// `x,y WxH`
    static func describe(_ rect: Rect) -> String {
        "\(number(rect.x)),\(number(rect.y)) \(number(rect.width))x\(number(rect.height))"
    }

    /// Whole numbers without a decimal point, others rounded to two places.
    static func number(_ value: Double) -> String {
        let rounded = (value * 100).rounded() / 100
        if rounded == rounded.rounded(), abs(rounded) < 1e15 {
            return String(Int(rounded))
        }
        return String(rounded)
    }

    /// A double-quoted string with `\`, `"` and control characters escaped, so a hostile title stays on one line.
    static func quote(_ text: String) -> String {
        var result = "\""
        for scalar in text.unicodeScalars {
            switch scalar {
            case "\\": result += "\\\\"
            case "\"": result += "\\\""
            case "\n": result += "\\n"
            case "\r": result += "\\r"
            case "\t": result += "\\t"
            default:
                if scalar.value < 0x20 || scalar.value == 0x7F {
                    result += "\\u{" + String(scalar.value, radix: 16) + "}"
                } else {
                    result.unicodeScalars.append(scalar)
                }
            }
        }
        return result + "\""
    }

    private static func oneLine(_ text: String) -> String {
        text.split(whereSeparator: { $0.isNewline }).joined(separator: " ")
    }

    private static func row(_ cells: [String]) -> String {
        cells.joined(separator: "  ")
    }

    private static func pad(_ text: String, _ width: Int) -> String {
        text + String(repeating: " ", count: max(0, width - text.count))
    }

    private static func padLeft(_ text: String, _ width: Int) -> String {
        String(repeating: " ", count: max(0, width - text.count)) + text
    }
}
