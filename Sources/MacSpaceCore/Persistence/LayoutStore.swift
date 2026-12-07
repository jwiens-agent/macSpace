import Foundation

/// Store failures that are not layout-content problems.
public enum LayoutStoreError: Error, Equatable {
    case alreadyExists(LayoutName)
    case writeFailed(String)

    public var message: String {
        switch self {
        case .alreadyExists(let name):
            return "layout '\(name.value)' already exists (use --force to overwrite)"
        case .writeFailed(let detail):
            return "layout could not be written: \(detail)"
        }
    }
}

extension LayoutStoreError: LocalizedError {
    public var errorDescription: String? { message }
}

/// What `list` shows for a readable layout.
public struct LayoutSummary: Equatable {
    public var capturedAt: Date
    public var appCount: Int
    public var windowCount: Int

    public init(capturedAt: Date, appCount: Int, windowCount: Int) {
        self.capturedAt = capturedAt
        self.appCount = appCount
        self.windowCount = windowCount
    }
}

/// One entry of `list`: the name (the file name without `.json`) and a summary or the reason the file is unusable.
public struct LayoutListing: Equatable {
    public var name: String
    public var result: Result<LayoutSummary, LayoutError>

    public init(name: String, result: Result<LayoutSummary, LayoutError>) {
        self.name = name
        self.result = result
    }
}

/// Layouts as `<directory>/<name>.json`.
public struct LayoutStore {
    public let directory: URL

    public init(directory: URL) {
        self.directory = directory
    }

    /// `$MACSPACE_LAYOUTS_DIR` when set and not empty, else `<home>/Library/Application Support/macSpace/layouts`.
    public static func defaultDirectory(environment: [String: String], homeDirectory: URL) -> URL {
        if let override = environment["MACSPACE_LAYOUTS_DIR"], !override.isEmpty {
            return URL(fileURLWithPath: override, isDirectory: true)
        }
        var url = homeDirectory
        for component in ["Library", "Application Support", "macSpace", "layouts"] {
            url.appendPathComponent(component, isDirectory: true)
        }
        return url
    }

    private func url(for name: LayoutName) -> URL {
        directory.appendingPathComponent(name.fileName, isDirectory: false)
    }

    public func exists(_ name: LayoutName) -> Bool {
        var isDirectory: ObjCBool = false
        let found = FileManager.default.fileExists(atPath: url(for: name).path, isDirectory: &isDirectory)
        return found && !isDirectory.boolValue
    }

    /// Throws `LayoutError` only: `notFound`, `unreadable`, or any case the codec raises.
    public func load(_ name: LayoutName) throws -> Layout {
        guard exists(name) else { throw LayoutError.notFound(name.value) }
        let data: Data
        do {
            data = try Data(contentsOf: url(for: name))
        } catch {
            throw LayoutError.unreadable("\(name.value): \(error.localizedDescription)")
        }
        return try LayoutCodec.decode(data, name: name.value)
    }

    /// Encodes first (so an invalid layout never touches the disk; `LayoutError.invalid` propagates), then writes
    /// atomically. Without `overwrite`, an existing file is left untouched and `alreadyExists` is thrown.
    public func save(_ layout: Layout, as name: LayoutName, overwrite: Bool = false) throws {
        let data = try LayoutCodec.encode(layout)
        if !overwrite && exists(name) {
            throw LayoutStoreError.alreadyExists(name)
        }
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try data.write(to: url(for: name), options: .atomic)
        } catch {
            throw LayoutStoreError.writeFailed("\(name.value): \(error.localizedDescription)")
        }
    }

    /// Throws `LayoutError.notFound` when there is no such layout.
    public func delete(_ name: LayoutName) throws {
        guard exists(name) else { throw LayoutError.notFound(name.value) }
        do {
            try FileManager.default.removeItem(at: url(for: name))
        } catch {
            throw LayoutError.unreadable("\(name.value): \(error.localizedDescription)")
        }
    }

    /// Every `*.json` file in the directory, sorted by name. A missing or empty directory gives `[]`.
    public func list() -> [LayoutListing] {
        let entries: [URL]
        do {
            entries = try FileManager.default.contentsOfDirectory(
                at: directory,
                includingPropertiesForKeys: [.isDirectoryKey],
                options: []
            )
        } catch {
            return []
        }
        var listings: [LayoutListing] = []
        for entry in entries where entry.pathExtension == "json" {
            let isDirectory = (try? entry.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
            if isDirectory == true { continue }
            let stem = entry.deletingPathExtension().lastPathComponent
            listings.append(LayoutListing(name: stem, result: summarize(entry, stem: stem)))
        }
        return listings.sorted { $0.name < $1.name }
    }

    private func summarize(_ file: URL, stem: String) -> Result<LayoutSummary, LayoutError> {
        do {
            let data: Data
            do {
                data = try Data(contentsOf: file)
            } catch {
                throw LayoutError.unreadable("\(stem): \(error.localizedDescription)")
            }
            let layout = try LayoutCodec.decode(data, name: stem)
            let windows = layout.apps.reduce(0) { $0 + $1.windows.count }
            return .success(
                LayoutSummary(capturedAt: layout.capturedAt, appCount: layout.apps.count, windowCount: windows)
            )
        } catch let error as LayoutError {
            return .failure(error)
        } catch {
            return .failure(.unreadable("\(stem): \(error.localizedDescription)"))
        }
    }
}
