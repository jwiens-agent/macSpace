/// A rectangle in global points: origin at the top-left of the primary display, y pointing down (PLAN D5).
public struct Rect: Codable, Equatable, Hashable {
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }
}

extension Rect {
    public var area: Double { width * height }

    public var center: (x: Double, y: Double) {
        (x: x + width / 2, y: y + height / 2)
    }

    /// The overlapping rectangle, or nil when the two rectangles do not overlap with positive area
    /// (rectangles that only touch along an edge do not intersect).
    public func intersection(_ other: Rect) -> Rect? {
        let left = max(x, other.x)
        let top = max(y, other.y)
        let right = min(x + width, other.x + other.width)
        let bottom = min(y + height, other.y + other.height)
        guard right > left, bottom > top else { return nil }
        return Rect(x: left, y: top, width: right - left, height: bottom - top)
    }

    /// Converts a Cocoa rectangle (origin at the bottom-left of the primary display, y up) to
    /// global top-left coordinates: `y' = primaryHeight - (y + height)`.
    public func flippedFromCocoa(primaryHeight: Double) -> Rect {
        Rect(x: x, y: primaryHeight - (y + height), width: width, height: height)
    }

    /// True when every component differs from `other` by at most `tolerance`.
    public func isClose(to other: Rect, tolerance: Double) -> Bool {
        let deltas = [x - other.x, y - other.y, width - other.width, height - other.height]
        return deltas.allSatisfy { abs($0) <= tolerance }
    }
}
