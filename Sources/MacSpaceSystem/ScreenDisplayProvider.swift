import AppKit
import CoreGraphics
import MacSpaceCore

/// Reads the connected displays from `NSScreen` and CoreGraphics (PLAN D5: global top-left points).
public struct ScreenDisplayProvider: DisplayProviding {
    public init() {}

    public func currentDisplays() -> [DisplayInfo] {
        var screens = NSScreen.screens
        if screens.isEmpty {
            // A non-app process can see no screens until NSApplication exists. The activation policy of a bare
            // process stays `.prohibited`, so this shows no Dock icon (PLAN section 8).
            _ = NSApplication.shared
            screens = NSScreen.screens
        }
        // The primary screen is the one whose Cocoa origin is (0, 0).
        let primary = screens.first { $0.frame.origin == .zero } ?? screens.first
        let primaryHeight = Double(primary?.frame.height ?? 0)
        return screens.compactMap { screen in
            guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else {
                return nil
            }
            let displayId = CGDirectDisplayID(number.uint32Value)
            let unmanagedUUID: Unmanaged<CFUUID>? = CGDisplayCreateUUIDFromDisplayID(displayId)
            guard let uuid = unmanagedUUID?.takeRetainedValue(),
                let uuidString = CFUUIDCreateString(nil, uuid) as String?
            else { return nil }
            return DisplayInfo(
                id: uuidString,
                name: screen.localizedName,
                isMain: CGDisplayIsMain(displayId) != 0,
                frame: Self.rect(CGDisplayBounds(displayId)),
                visibleFrame: Self.rect(screen.visibleFrame).flippedFromCocoa(primaryHeight: primaryHeight),
                scale: Double(screen.backingScaleFactor)
            )
        }
    }

    private static func rect(_ r: CGRect) -> Rect {
        Rect(x: Double(r.origin.x), y: Double(r.origin.y), width: Double(r.size.width), height: Double(r.size.height))
    }
}
