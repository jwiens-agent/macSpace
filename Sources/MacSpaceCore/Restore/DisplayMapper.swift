/// Why a saved display was mapped to a particular connected display (PLAN 4.2).
public enum DisplayMappingReason: String, Equatable {
    case sameId
    case sameName
    case mainFallback
}

/// The connected display chosen for a saved display.
public struct DisplayMapping: Equatable {
    public let saved: DisplayInfo
    public let target: DisplayInfo
    public let reason: DisplayMappingReason

    public init(saved: DisplayInfo, target: DisplayInfo, reason: DisplayMappingReason) {
        self.saved = saved
        self.target = target
        self.reason = reason
    }
}

/// Pure display and frame mapping used by restore (PLAN 4.2).
public enum DisplayMapper {
    /// Picks the connected display for a saved display: same id, else same name (preferring one with the
    /// same frame size, then the first), else the main display. When `connected` has no main display the
    /// first one is used; when it is empty the saved display maps to itself.
    public static func target(for saved: DisplayInfo, among connected: [DisplayInfo]) -> DisplayMapping {
        if let match = connected.first(where: { $0.id == saved.id }) {
            return DisplayMapping(saved: saved, target: match, reason: .sameId)
        }
        let sameName = connected.filter { $0.name == saved.name }
        if !sameName.isEmpty {
            let sameSize = sameName.first {
                $0.frame.width == saved.frame.width && $0.frame.height == saved.frame.height
            }
            return DisplayMapping(saved: saved, target: sameSize ?? sameName[0], reason: .sameName)
        }
        let main = connected.first(where: { $0.isMain }) ?? connected.first ?? saved
        return DisplayMapping(saved: saved, target: main, reason: .mainFallback)
    }

    /// Maps a frame from the saved display to the target display. Equal visible frames return the frame
    /// unchanged (no clamp). Otherwise the frame is translated and scaled proportionally between the two
    /// visible frames, rounded to whole points and clamped into the target's visible frame.
    public static func mapFrame(_ frame: Rect, from saved: DisplayInfo, to target: DisplayInfo) -> Rect {
        let s = saved.visibleFrame
        let t = target.visibleFrame
        if s == t { return frame }
        guard s.width > 0, s.height > 0 else { return clamp(frame, to: t) }
        let scaleX = t.width / s.width
        let scaleY = t.height / s.height
        let mapped = Rect(
            x: (t.x + (frame.x - s.x) * scaleX).rounded(),
            y: (t.y + (frame.y - s.y) * scaleY).rounded(),
            width: (frame.width * scaleX).rounded(),
            height: (frame.height * scaleY).rounded()
        )
        return clamp(mapped, to: t)
    }

    /// Shrinks the frame to fit `visible` and moves it fully inside.
    public static func clamp(_ frame: Rect, to visible: Rect) -> Rect {
        let width = min(frame.width, visible.width)
        let height = min(frame.height, visible.height)
        let x = min(max(frame.x, visible.x), visible.x + visible.width - width)
        let y = min(max(frame.y, visible.y), visible.y + visible.height - height)
        return Rect(x: x, y: y, width: width, height: height)
    }
}
