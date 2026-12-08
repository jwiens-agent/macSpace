import MacSpaceCore
import MacSpaceTestSupport
import XCTest

/// Tester checks for the T12 round-1 changes (D12 no lookup by name, comment hardening).
final class ScriptExporterTesterTests: XCTestCase {
    private func validFixtureNames() throws -> [String] {
        let base = try XCTUnwrap(Bundle.module.resourceURL)
        let dir = base.appendingPathComponent("Fixtures/layouts/valid")
        return try FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "json" }
            .map { $0.deletingPathExtension().lastPathComponent }
            .sorted()
    }

    private func load(_ name: String) throws -> Layout {
        let base = try XCTUnwrap(Bundle.module.resourceURL)
        let url = base.appendingPathComponent("Fixtures/layouts/valid/\(name).json")
        return try LayoutCodec.decode(Data(contentsOf: url), name: name)
    }

    func testHostileFixtureIsPresentAndEveryFixtureHasZeroLookupsByName() throws {
        let names = try validFixtureNames()
        XCTAssertTrue(names.contains("hostile-comments"))
        for name in names {
            for format in ExportFormat.allCases {
                let script = ScriptExporter.generate(layout: try load(name), name: name, format: format)
                let hits = script.components(separatedBy: "whose name is").count - 1
                XCTAssertEqual(hits, 0, "\(name) \(format.rawValue)")
            }
        }
    }

    func testHostileFixtureHasOneHeredocDelimiterAndNoInjectedCommandLine() throws {
        let layout = try load("hostile-comments")
        let zsh = ScriptExporter.generate(layout: layout, name: "hostile-comments", format: .zsh)
        let lines = zsh.components(separatedBy: "\n")
        XCTAssertEqual(lines.filter { $0 == "MACSPACE_APPLESCRIPT" }.count, 1)
        XCTAssertFalse(lines.contains { $0.trimmingCharacters(in: .whitespaces) == "touch /tmp/pwned" })
        for format in ExportFormat.allCases {
            let script = ScriptExporter.generate(layout: layout, name: "hostile-comments", format: format)
            for line in script.components(separatedBy: "\n") where line.hasPrefix("-- ") || line.hasPrefix("# ") {
                XCTAssertFalse(line.contains("\u{AC}"), line)
            }
        }
    }

    func testPathOnlyAppAmongBundleIdAppsStillPlacesTheOthers() {
        let oldWindow = LayoutBuilder.window("w", x: 1, y: 2, width: 300, height: 200, order: 0)
        let safariWindow = LayoutBuilder.window("w", x: 10, y: 20, width: 300, height: 200, order: 0)
        let layout = LayoutBuilder.singleDisplay()
            .app("Old \"App\"", bundlePath: "/Applications/Old.app", windows: [oldWindow])
            .app(
                "Safari", bundleId: "com.apple.Safari", bundlePath: "/Applications/Safari.app",
                windows: [safariWindow]
            )
            .build()
        for format in ExportFormat.allCases {
            let script = ScriptExporter.generate(layout: layout, name: "mixed", format: format)
            XCTAssertFalse(script.contains("whose name is"), format.rawValue)
            XCTAssertTrue(script.contains("whose bundle identifier is \"com.apple.Safari\""), format.rawValue)
            XCTAssertTrue(script.contains("has no bundle identifier; windows not placed"), format.rawValue)
            XCTAssertTrue(script.contains("set position"), format.rawValue)
        }
    }
}
