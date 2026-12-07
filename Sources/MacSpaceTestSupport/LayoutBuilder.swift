import Foundation
import MacSpaceCore

/// Compact construction of valid `Layout` values in tests. Every method returns a modified copy, so a
/// builder can be shared and extended:
///
///     let layout = LayoutBuilder.twoDisplays()
///         .app("Safari", bundleId: "com.apple.Safari", windows: [
///             LayoutBuilder.window("Apple", x: 100, y: 100, width: 800, height: 600)
///         ])
///         .build()
public struct LayoutBuilder {
    public static let mainDisplayId = "main-display"
    public static let sideDisplayId = "side-display"
    /// 2023-11-14T22:13:20Z, a whole second so encoding round-trips exactly.
    public static let defaultCapturedAt = Date(timeIntervalSince1970: 1_700_000_000)

    public var capturedAt: Date
    public var displays: [DisplayInfo]
    public var apps: [AppEntry]

    public init(
        capturedAt: Date = LayoutBuilder.defaultCapturedAt,
        displays: [DisplayInfo] = [],
        apps: [AppEntry] = []
    ) {
        self.capturedAt = capturedAt
        self.displays = displays
        self.apps = apps
    }

    // MARK: Presets

    /// One 1512x982 main display with a 37-point menu bar.
    public static func singleDisplay() -> LayoutBuilder {
        LayoutBuilder().display(
            id: mainDisplayId,
            name: "Built-in Display",
            isMain: true,
            frame: Rect(x: 0, y: 0, width: 1512, height: 982),
            visibleFrame: Rect(x: 0, y: 37, width: 1512, height: 945)
        )
    }

    /// The main display plus a 2560x1440 display to its right whose top edge is 200 points above the main one.
    public static func twoDisplays() -> LayoutBuilder {
        singleDisplay().display(
            id: sideDisplayId,
            name: "Side Display",
            isMain: false,
            frame: Rect(x: 1512, y: -200, width: 2560, height: 1440)
        )
    }

    // MARK: Building blocks

    public func display(
        id: String,
        name: String,
        isMain: Bool,
        frame: Rect,
        visibleFrame: Rect? = nil,
        scale: Double = 2
    ) -> LayoutBuilder {
        var copy = self
        copy.displays.append(
            DisplayInfo(
                id: id,
                name: name,
                isMain: isMain,
                frame: frame,
                visibleFrame: visibleFrame ?? frame,
                scale: scale
            )
        )
        return copy
    }

    public func app(
        _ name: String,
        bundleId: String? = nil,
        bundlePath: String? = nil,
        hidden: Bool = false,
        windows: [WindowEntry] = []
    ) -> LayoutBuilder {
        var copy = self
        // An app needs a bundle id or a path to be valid; default to a path derived from the name.
        let path = (bundleId == nil && bundlePath == nil) ? "/Applications/\(name).app" : bundlePath
        copy.apps.append(AppEntry(name: name, bundleId: bundleId, bundlePath: path, hidden: hidden, windows: windows))
        return copy
    }

    /// A window with `relativeFrame` left at the frame offset by its display's origin, as `save` records it.
    /// Pass `displayOrigin` when the window is on a display whose frame does not start at (0, 0).
    public static func window(
        _ title: String,
        x: Double,
        y: Double,
        width: Double,
        height: Double,
        displayId: String = LayoutBuilder.mainDisplayId,
        displayOrigin: (x: Double, y: Double) = (0, 0),
        minimized: Bool = false,
        fullScreen: Bool = false,
        order: Int = 0
    ) -> WindowEntry {
        WindowEntry(
            title: title,
            frame: Rect(x: x, y: y, width: width, height: height),
            displayId: displayId,
            relativeFrame: Rect(x: x - displayOrigin.x, y: y - displayOrigin.y, width: width, height: height),
            minimized: minimized,
            fullScreen: fullScreen,
            order: order
        )
    }

    // MARK: Output

    public func build() -> Layout {
        Layout(capturedAt: capturedAt, displays: displays, apps: apps)
    }

    /// The layout as it would be written to disk.
    public func encoded() throws -> Data {
        try LayoutCodec.encode(build())
    }
}
