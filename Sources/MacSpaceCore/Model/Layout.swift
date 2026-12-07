import Foundation

public struct Layout: Codable, Equatable {
    public var schemaVersion: Int
    public var macspaceVersion: String
    public var capturedAt: Date
    public var displays: [DisplayInfo]
    public var apps: [AppEntry]

    public init(
        schemaVersion: Int = MacSpaceVersion.schemaVersion,
        macspaceVersion: String = MacSpaceVersion.current,
        capturedAt: Date,
        displays: [DisplayInfo],
        apps: [AppEntry]
    ) {
        self.schemaVersion = schemaVersion
        self.macspaceVersion = macspaceVersion
        self.capturedAt = capturedAt
        self.displays = displays
        self.apps = apps
    }
}

public struct DisplayInfo: Codable, Equatable {
    public var id: String
    public var name: String
    public var isMain: Bool
    public var frame: Rect
    public var visibleFrame: Rect
    public var scale: Double

    public init(id: String, name: String, isMain: Bool, frame: Rect, visibleFrame: Rect, scale: Double) {
        self.id = id
        self.name = name
        self.isMain = isMain
        self.frame = frame
        self.visibleFrame = visibleFrame
        self.scale = scale
    }
}

public struct AppEntry: Codable, Equatable {
    public var name: String
    public var bundleId: String?
    public var bundlePath: String?
    public var hidden: Bool
    public var windows: [WindowEntry]

    public init(name: String, bundleId: String?, bundlePath: String?, hidden: Bool, windows: [WindowEntry]) {
        self.name = name
        self.bundleId = bundleId
        self.bundlePath = bundlePath
        self.hidden = hidden
        self.windows = windows
    }
}

public struct WindowEntry: Codable, Equatable {
    public var title: String
    public var frame: Rect
    public var displayId: String
    public var relativeFrame: Rect
    public var minimized: Bool
    public var fullScreen: Bool
    public var order: Int

    public init(
        title: String,
        frame: Rect,
        displayId: String,
        relativeFrame: Rect,
        minimized: Bool,
        fullScreen: Bool,
        order: Int
    ) {
        self.title = title
        self.frame = frame
        self.displayId = displayId
        self.relativeFrame = relativeFrame
        self.minimized = minimized
        self.fullScreen = fullScreen
        self.order = order
    }
}
