import ApplicationServices
import CoreGraphics
import Foundation
import MacSpaceCore

/// Accessibility adapter. The read side lives here; the write methods arrive in T14.
///
/// Window titles come from Accessibility and z-order from `CGWindowListCopyWindowInfo`, reading only pid, layer
/// and bounds, so no Screen Recording permission is needed (PLAN D7). No private APIs (PLAN D8).
public final class AXWindowSystem: WindowSystem {
    /// Limit for one Accessibility message. It applies per message, to the app element and to every registered
    /// window element. It does not bound the whole capture: an unresponsive app can still cost this long for
    /// each request (PLAN section 8; see the owner checklist).
    static let messagingTimeout: Float = 1.0

    private var elements: [MacSpaceCore.WindowRef: AXUIElement] = [:]
    private var nextRaw = 1

    public init() {}

    public func windows(of pid: Int32) throws -> [LiveWindow] {
        let app = AXUIElementCreateApplication(pid)
        _ = AXUIElementSetMessagingTimeout(app, Self.messagingTimeout)
        let (value, error) = read(app, kAXWindowsAttribute)
        if error == .noValue || error == .attributeUnsupported { return [] }
        guard error == .success else { throw Self.map(error, pid: pid) }
        guard let list = value as? [AXUIElement] else { return [] }
        return list.compactMap(liveWindow)
    }

    public func frontToBackFrames() -> [ZOrderEntry] {
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        guard let list = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else { return [] }
        return list.compactMap { info in
            guard (info[kCGWindowLayer as String] as? NSNumber)?.intValue == 0,
                let pid = (info[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value,
                let bounds = info[kCGWindowBounds as String] as? NSDictionary,
                let rect = CGRect(dictionaryRepresentation: bounds as CFDictionary)
            else { return nil }
            return ZOrderEntry(pid: pid, frame: Self.rect(origin: rect.origin, size: rect.size))
        }
    }

    public func frame(of window: MacSpaceCore.WindowRef) throws -> Rect {
        guard let element = elements[window] else { throw SystemError.windowGone(window) }
        let (position, positionError) = read(element, kAXPositionAttribute)
        guard positionError == .success else { throw Self.map(positionError, window: window) }
        let (size, sizeError) = read(element, kAXSizeAttribute)
        guard sizeError == .success else { throw Self.map(sizeError, window: window) }
        guard let origin = Self.point(position), let extent = Self.size(size) else {
            throw SystemError.operationFailed("window position or size is not readable")
        }
        return Self.rect(origin: origin, size: extent)
    }

    public func setPosition(_ window: MacSpaceCore.WindowRef, x: Double, y: Double) throws {
        throw SystemError.notImplemented("setPosition is added in T14")
    }

    public func setSize(_ window: MacSpaceCore.WindowRef, width: Double, height: Double) throws {
        throw SystemError.notImplemented("setSize is added in T14")
    }

    public func setMinimized(_ window: MacSpaceCore.WindowRef, _ value: Bool) throws {
        throw SystemError.notImplemented("setMinimized is added in T14")
    }

    public func setFullScreen(_ window: MacSpaceCore.WindowRef, _ value: Bool) throws {
        throw SystemError.notImplemented("setFullScreen is added in T14")
    }

    public func raise(_ window: MacSpaceCore.WindowRef) throws {
        throw SystemError.notImplemented("raise is added in T14")
    }

    // MARK: Attribute decoding

    /// Decodes one window element. A window whose position or size cannot be read has no frame to record, so it is
    /// left out; nothing is invented for it.
    private func liveWindow(_ element: AXUIElement) -> LiveWindow? {
        _ = AXUIElementSetMessagingTimeout(element, Self.messagingTimeout)
        guard let origin = Self.point(read(element, kAXPositionAttribute).value),
            let extent = Self.size(read(element, kAXSizeAttribute).value)
        else { return nil }
        let ref = MacSpaceCore.WindowRef(raw: nextRaw)
        nextRaw += 1
        elements[ref] = element
        return LiveWindow(
            ref: ref,
            title: read(element, kAXTitleAttribute).value as? String ?? "",
            frame: Self.rect(origin: origin, size: extent),
            isStandard: read(element, kAXSubroleAttribute).value as? String == kAXStandardWindowSubrole,
            minimized: read(element, kAXMinimizedAttribute).value as? Bool ?? false,
            fullScreen: read(element, "AXFullScreen").value as? Bool ?? false
        )
    }

    private func read(_ element: AXUIElement, _ attribute: String) -> (value: CFTypeRef?, error: AXError) {
        var value: CFTypeRef?
        let error = AXUIElementCopyAttributeValue(element, attribute as CFString, &value)
        return (value, error)
    }

    private static func point(_ value: CFTypeRef?) -> CGPoint? {
        guard let value, CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        var point = CGPoint.zero
        guard AXValueGetValue(value as! AXValue, .cgPoint, &point) else { return nil }
        return point
    }

    private static func size(_ value: CFTypeRef?) -> CGSize? {
        guard let value, CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        var size = CGSize.zero
        guard AXValueGetValue(value as! AXValue, .cgSize, &size) else { return nil }
        return size
    }

    private static func rect(origin: CGPoint, size: CGSize) -> Rect {
        Rect(x: Double(origin.x), y: Double(origin.y), width: Double(size.width), height: Double(size.height))
    }

    /// Error mapping: Accessibility disabled is a permission problem; a dead element is a gone app or window.
    private static func map(
        _ error: AXError,
        pid: Int32? = nil,
        window: MacSpaceCore.WindowRef? = nil
    ) -> SystemError {
        switch error {
        case .apiDisabled:
            return .permissionDenied
        case .invalidUIElement:
            if let window { return .windowGone(window) }
            if let pid { return .appNotRunning(pid) }
            return .operationFailed("Accessibility error \(error.rawValue)")
        default:
            return .operationFailed("Accessibility error \(error.rawValue)")
        }
    }
}
