/// How a saved window was paired with a live window.
public enum MatchKind: String, Equatable {
    case title
    case order
}

/// One saved window paired with a live window. `savedIndex` is the index into the `saved` array given to `match`.
public struct WindowPair: Equatable {
    public var savedIndex: Int
    public var live: LiveWindow
    public var by: MatchKind

    public init(savedIndex: Int, live: LiveWindow, by: MatchKind) {
        self.savedIndex = savedIndex
        self.live = live
        self.by = by
    }
}

public struct WindowMatchResult: Equatable {
    /// Ordered by saved window `order`.
    public var pairs: [WindowPair]
    /// Indices into the `saved` array, in saved `order`.
    public var unmatchedSaved: [Int]
    /// Standard live windows that were not paired, in AX order. They are never touched.
    public var extraLive: [WindowRef]

    public init(pairs: [WindowPair], unmatchedSaved: [Int], extraLive: [WindowRef]) {
        self.pairs = pairs
        self.unmatchedSaved = unmatchedSaved
        self.extraLive = extraLive
    }
}

/// Pairs the saved windows of one app with its live windows (PLAN 4.3).
public enum WindowMatcher {
    public static func match(saved: [WindowEntry], live: [LiveWindow]) -> WindowMatchResult {
        // Stable sort by `order`, ties broken by array position.
        let savedOrder = saved.indices.sorted { a, b in
            saved[a].order != saved[b].order ? saved[a].order < saved[b].order : a < b
        }
        let candidates = live.filter { $0.isStandard }
        var used = Set<Int>()  // positions in `candidates`
        var matched: [Int: (Int, MatchKind)] = [:]  // savedIndex -> (candidate position, kind)

        // Pass 1: exact title, non-empty titles only (Q4).
        for s in savedOrder where !saved[s].title.isEmpty {
            let title = saved[s].title
            let free = candidates.indices.filter { !used.contains($0) }
            if let c = free.first(where: { candidates[$0].title == title }) {
                used.insert(c)
                matched[s] = (c, .title)
            }
        }

        // Pass 2: remaining saved windows with remaining live windows, in order.
        var freeLive = candidates.indices.filter { !used.contains($0) }[...]
        for s in savedOrder where matched[s] == nil {
            guard let c = freeLive.first else { break }
            freeLive = freeLive.dropFirst()
            used.insert(c)
            matched[s] = (c, .order)
        }

        var pairs: [WindowPair] = []
        var unmatched: [Int] = []
        for s in savedOrder {
            if let (c, kind) = matched[s] {
                pairs.append(WindowPair(savedIndex: s, live: candidates[c], by: kind))
            } else {
                unmatched.append(s)
            }
        }
        let extra = candidates.indices.filter { !used.contains($0) }.map { candidates[$0].ref }
        return WindowMatchResult(pairs: pairs, unmatchedSaved: unmatched, extraLive: extra)
    }
}
