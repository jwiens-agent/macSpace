import ApplicationServices
import Foundation
import MacSpaceCore

/// Permission checks. Neither method ever shows a system prompt.
public struct LivePermissionChecker: PermissionChecking {
    public init() {}

    public func accessibilityTrusted() -> Bool {
        // The key is the value of kAXTrustedCheckOptionPrompt. `false` means: do not prompt.
        let options = ["AXTrustedCheckOptionPrompt": false] as CFDictionary
        return AXIsProcessTrustedWithOptions(options)
    }

    public func automationState(targetBundleId: String) -> PermissionState {
        let target = NSAppleEventDescriptor(bundleIdentifier: targetBundleId)
        let status = AEDeterminePermissionToAutomateTarget(target.aeDesc, typeWildCard, typeWildCard, false)
        switch status {
        case 0: return .granted
        case -1743: return .denied  // errAEEventNotPermitted
        case -1744: return .notDetermined  // errAEEventWouldRequireUserConsent
        default: return .unknown
        }
    }
}
