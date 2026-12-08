import Foundation
import MacSpaceCore

/// Spins the run loop while waiting, so `NSWorkspace` state keeps updating (PLAN D4).
public struct RunLoopClock: Clock {
    public init() {}

    public func now() -> Double {
        ProcessInfo.processInfo.systemUptime
    }

    public func sleep(_ seconds: Double) {
        let deadline = Date(timeIntervalSinceNow: seconds)
        // A run loop with no sources returns at once, so a timer keeps it running until the deadline.
        let timer = Timer(timeInterval: max(seconds, 0), repeats: false) { _ in }
        RunLoop.current.add(timer, forMode: .default)
        while Date() < deadline {
            RunLoop.current.run(mode: .default, before: deadline)
        }
        timer.invalidate()
    }
}
