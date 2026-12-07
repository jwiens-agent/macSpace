import Foundation

/// Turns what the system reported (displays, apps, windows, z-order) into a `Layout` (PLAN 4.1). Pure: no system access.
public enum LayoutAssembler {
    public static func assemble(
        displays: [DisplayInfo],
        apps: [(RunningApp, [LiveWindow])],
        zOrder: [ZOrderEntry],
        capturedAt: Date,
        version: String
    ) -> Layout {
        // Rule 1: regular apps only; standard windows with a positive size only.
        let kept: [(app: RunningApp, windows: [LiveWindow])] = apps.filter { $0.0.isRegular }.map { pair in
            (pair.0, pair.1.filter { $0.isStandard && $0.frame.width > 0 && $0.frame.height > 0 })
        }

        // Rule 3: order. A flat list of every kept window, in app order and then AX order.
        struct Slot {
            let appIndex: Int
            let windowIndex: Int
            let pid: Int32
            let window: LiveWindow
        }
        var slots: [Slot] = []
        for (appIndex, entry) in kept.enumerated() {
            for (windowIndex, window) in entry.windows.enumerated() {
                slots.append(Slot(appIndex: appIndex, windowIndex: windowIndex, pid: entry.app.pid, window: window))
            }
        }
        var claimed = Array(repeating: false, count: slots.count)
        var sequence: [Int] = []  // slot indexes, front to back
        for entry in zOrder {
            // A minimized window is never on screen, so it cannot match a z-order entry.
            let match = slots.indices.first { index in
                !claimed[index] && slots[index].pid == entry.pid && !slots[index].window.minimized
                    && slots[index].window.frame.isClose(to: entry.frame, tolerance: 1)
            }
            if let match {
                claimed[match] = true
                sequence.append(match)
            }
        }
        for index in slots.indices where !claimed[index] {
            sequence.append(index)
        }
        var orderOfSlot = Array(repeating: 0, count: slots.count)
        for (position, index) in sequence.enumerated() {
            orderOfSlot[index] = position
        }

        // Rule 2 and entry construction.
        var slotCursor = 0
        let entries: [AppEntry] = kept.map { entry in
            let windows: [WindowEntry] = entry.windows.map { window in
                defer { slotCursor += 1 }
                let display = displayFor(window.frame, in: displays)
                let origin = display?.frame ?? Rect(x: 0, y: 0, width: 0, height: 0)
                return WindowEntry(
                    title: window.title,
                    frame: window.frame,
                    displayId: display?.id ?? "",
                    relativeFrame: Rect(
                        x: window.frame.x - origin.x,
                        y: window.frame.y - origin.y,
                        width: window.frame.width,
                        height: window.frame.height
                    ),
                    minimized: window.minimized,
                    fullScreen: window.fullScreen,
                    order: orderOfSlot[slotCursor]
                )
            }
            return AppEntry(
                name: entry.app.name,
                bundleId: entry.app.bundleId,
                bundlePath: entry.app.bundlePath,
                hidden: entry.app.hidden,
                windows: windows
            )
        }

        // Rule 4: whole seconds, so the JSON round trip is exact.
        let whole = Date(timeIntervalSince1970: capturedAt.timeIntervalSince1970.rounded(.down))
        return Layout(
            schemaVersion: MacSpaceVersion.schemaVersion,
            macspaceVersion: version,
            capturedAt: whole,
            displays: displays,
            apps: entries
        )
    }

    /// The display with the largest overlap. Ties go to the earlier display. No overlap means the main display
    /// (or the first display when none is marked main).
    static func displayFor(_ frame: Rect, in displays: [DisplayInfo]) -> DisplayInfo? {
        var best: DisplayInfo?
        var bestArea = 0.0
        for display in displays {
            let area = frame.intersection(display.frame)?.area ?? 0
            if area > bestArea {
                best = display
                bestArea = area
            }
        }
        return best ?? displays.first { $0.isMain } ?? displays.first
    }
}
