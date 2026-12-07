import MacSpaceCore
import MacSpaceTestSupport
import XCTest

final class ScriptExporterTests: XCTestCase {
    // MARK: Fixtures

    private func fixtureURLs() throws -> [URL] {
        let base = try XCTUnwrap(Bundle.module.resourceURL)
        let dir = base.appendingPathComponent("Fixtures/layouts/valid")
        let urls = try FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "json" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
        XCTAssertFalse(urls.isEmpty)
        return urls
    }

    private func loadFixture(_ name: String) throws -> Layout {
        let base = try XCTUnwrap(Bundle.module.resourceURL)
        let url = base.appendingPathComponent("Fixtures/layouts/valid/\(name).json")
        return try LayoutCodec.decode(Data(contentsOf: url), name: name)
    }

    /// One display, Safari with two windows (the second minimized, with a quote in the title), Notes hidden with
    /// only a bundle id and no windows.
    private var smallLayout: Layout {
        LayoutBuilder.singleDisplay()
            .app(
                "Safari",
                bundleId: "com.apple.Safari",
                bundlePath: "/Applications/Safari.app",
                windows: [
                    LayoutBuilder.window("Apple", x: 100, y: 100, width: 800, height: 600, order: 0),
                    LayoutBuilder.window(
                        "Say \"hi\"", x: 200, y: 150.4, width: 640, height: 480, minimized: true, order: 1),
                ]
            )
            .app("Notes", bundleId: "com.apple.Notes", hidden: true)
            .build()
    }

    // MARK: Running the system tools

    /// Runs a tool and returns its exit status and stderr. Throws if the tool cannot be started.
    private func run(_ tool: String, _ arguments: [String], stdin: String? = nil) throws -> (Int32, String) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: tool)
        process.arguments = arguments
        let err = Pipe()
        process.standardError = err
        process.standardOutput = FileHandle.nullDevice
        let input = Pipe()
        process.standardInput = input
        try process.run()
        if let stdin { input.fileHandleForWriting.write(Data(stdin.utf8)) }
        try input.fileHandleForWriting.close()
        let errData = err.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return (process.terminationStatus, String(decoding: errData, as: UTF8.self))
    }

    private var hasMacTools: Bool {
        FileManager.default.isExecutableFile(atPath: "/usr/bin/osacompile")
    }

    // MARK: AC1: every valid fixture compiles

    func testGeneratedZshPassesZshSyntaxCheckForEveryValidFixture() throws {
        guard FileManager.default.isExecutableFile(atPath: "/bin/zsh") else {
            throw XCTSkip("/bin/zsh is not available")
        }
        for url in try fixtureURLs() {
            let name = url.deletingPathExtension().lastPathComponent
            let layout = try loadFixture(name)
            let script = ScriptExporter.generate(layout: layout, name: name, format: .zsh)
            let (status, stderr) = try run("/bin/zsh", ["-n"], stdin: script)
            XCTAssertEqual(status, 0, "zsh -n failed for \(name): \(stderr)")
        }
    }

    func testGeneratedAppleScriptPassesOsacompileForEveryValidFixture() throws {
        guard hasMacTools else { throw XCTSkip("osacompile is not available (not macOS)") }
        for url in try fixtureURLs() {
            let name = url.deletingPathExtension().lastPathComponent
            let layout = try loadFixture(name)
            let script = ScriptExporter.generate(layout: layout, name: name, format: .applescript)
            let source = FileManager.default.temporaryDirectory.appendingPathComponent("macspace-\(UUID()).applescript")
            let compiled = FileManager.default.temporaryDirectory.appendingPathComponent("macspace-\(UUID()).scpt")
            defer {
                try? FileManager.default.removeItem(at: source)
                try? FileManager.default.removeItem(at: compiled)
            }
            try Data(script.utf8).write(to: source)
            let (status, stderr) = try run("/usr/bin/osacompile", ["-o", compiled.path, source.path])
            XCTAssertEqual(status, 0, "osacompile failed for \(name): \(stderr)")
        }
    }

    func testZshHeredocBodyOfEveryFixtureCompilesAsAppleScript() throws {
        guard hasMacTools else { throw XCTSkip("osacompile is not available (not macOS)") }
        for url in try fixtureURLs() {
            let name = url.deletingPathExtension().lastPathComponent
            let script = ScriptExporter.generate(layout: try loadFixture(name), name: name, format: .zsh)
            let lines = script.components(separatedBy: "\n")
            let start = try XCTUnwrap(lines.firstIndex { $0.hasPrefix("osascript <<'") })
            let end = try XCTUnwrap(lines.lastIndex(of: "MACSPACE_APPLESCRIPT"))
            let body = lines[(start + 1)..<end].joined(separator: "\n") + "\n"
            let source = FileManager.default.temporaryDirectory.appendingPathComponent("macspace-\(UUID()).applescript")
            let compiled = FileManager.default.temporaryDirectory.appendingPathComponent("macspace-\(UUID()).scpt")
            defer {
                try? FileManager.default.removeItem(at: source)
                try? FileManager.default.removeItem(at: compiled)
            }
            try Data(body.utf8).write(to: source)
            let (status, stderr) = try run("/usr/bin/osacompile", ["-o", compiled.path, source.path])
            XCTAssertEqual(status, 0, "osacompile failed for the zsh body of \(name): \(stderr)")
        }
    }

    // MARK: AC3: no tell application other than System Events; open -b

    func testNoTellApplicationOtherThanSystemEvents() throws {
        for url in try fixtureURLs() {
            let name = url.deletingPathExtension().lastPathComponent
            for format in ExportFormat.allCases {
                let script = ScriptExporter.generate(layout: try loadFixture(name), name: name, format: format)
                for line in script.components(separatedBy: "\n") where line.contains("tell application \"") {
                    XCTAssertEqual(
                        line.trimmingCharacters(in: .whitespaces), "tell application \"System Events\"",
                        "\(name) \(format.rawValue)")
                }
                XCTAssertFalse(script.contains("tell application \(ScriptQuoting.appleScript("Safari"))"))
            }
        }
    }

    func testLaunchUsesOpenWithBundleIdThenPath() {
        let zsh = ScriptExporter.generate(layout: smallLayout, name: "small", format: .zsh)
        XCTAssertTrue(
            zsh.contains("open -g -b 'com.apple.Safari' 2>/dev/null \\\n    || open -g -a '/Applications/Safari.app'"))
        XCTAssertTrue(zsh.contains("open -g -b 'com.apple.Notes' 2>/dev/null \\\n    || print -u2 -r --"))
        let script = ScriptExporter.generate(layout: smallLayout, name: "small", format: .applescript)
        XCTAssertTrue(script.contains("do shell script \"/usr/bin/open -g -b \" & quoted form of \"com.apple.Safari\""))
        XCTAssertTrue(
            script.contains("do shell script \"/usr/bin/open -g -a \" & quoted form of \"/Applications/Safari.app\""))
    }

    func testAppWithoutBundleIdIsLaunchedByPathButNotPlaced() {
        let layout = LayoutBuilder.singleDisplay()
            .app(
                "Old App", bundlePath: "/Applications/Old.app",
                windows: [LayoutBuilder.window("w", x: 1, y: 2, width: 3, height: 4)]
            )
            .build()
        let zsh = ScriptExporter.generate(layout: layout, name: "x", format: .zsh)
        XCTAssertTrue(zsh.contains("open -g -a '/Applications/Old.app' 2>/dev/null \\\n    || print -u2 -r --"))
        XCTAssertFalse(zsh.contains("open -g -b"))
        let script = ScriptExporter.generate(layout: layout, name: "x", format: .applescript)
        XCTAssertTrue(
            script.contains("do shell script \"/usr/bin/open -g -a \" & quoted form of \"/Applications/Old.app\""))
        for (format, text) in [(ExportFormat.zsh, zsh), (.applescript, script)] {
            XCTAssertTrue(
                text.contains("log \"macspace: Old App has no bundle identifier; windows not placed\""),
                format.rawValue)
            XCTAssertFalse(text.contains("whose name is"), format.rawValue)
            XCTAssertFalse(text.contains("set position"), format.rawValue)
            XCTAssertFalse(text.contains("repeat"), format.rawValue)
            XCTAssertFalse(text.contains("tell application \"System Events\""), format.rawValue)
        }
    }

    func testNoValidFixtureGeneratesLookupByName() throws {
        for url in try fixtureURLs() {
            let name = url.deletingPathExtension().lastPathComponent
            for format in ExportFormat.allCases {
                let script = ScriptExporter.generate(layout: try loadFixture(name), name: name, format: format)
                XCTAssertFalse(script.contains("whose name is"), "\(name) \(format.rawValue)")
            }
        }
    }

    // MARK: AC4: header

    func testHeaderListsEveryLimitationTheLayoutNameAndDate() {
        for format in ExportFormat.allCases {
            let script = ScriptExporter.generate(layout: smallLayout, name: "work-setup", format: format)
            let marker = format == .zsh ? "# " : "-- "
            XCTAssertTrue(script.contains("\(marker)Layout: work-setup\n"))
            XCTAssertTrue(script.contains("\(marker)Captured: 2023-11-14T22:13:20Z\n"))
            XCTAssertTrue(script.contains("generated by macspace \(MacSpaceVersion.current)"))
            for limitation in [
                "No display remapping",
                "matched by order per app, not by title",
                "Accessibility and Automation (System Events) permission",
                "not installed are skipped",
                "Apps saved without a bundle identifier are launched but their windows are not placed.",
                "Spaces are not handled",
                "Minimized, full-screen and hidden states and the stacking order are best effort",
            ] {
                XCTAssertTrue(script.contains(limitation), "\(format.rawValue): \(limitation)")
            }
        }
    }

    func testZshStartsWithShebangAndAppleScriptDoesNot() {
        XCTAssertTrue(ScriptExporter.generate(layout: smallLayout, name: "s", format: .zsh).hasPrefix("#!/bin/zsh\n"))
        XCTAssertTrue(ScriptExporter.generate(layout: smallLayout, name: "s", format: .applescript).hasPrefix("-- "))
    }

    // MARK: Behaviour of the body

    func testWindowsAreSortedByOrderAndStatesAreExported() {
        let layout = LayoutBuilder.singleDisplay()
            .app(
                "A", bundleId: "a",
                windows: [
                    LayoutBuilder.window("second", x: 20, y: 20, width: 20, height: 20, fullScreen: true, order: 5),
                    LayoutBuilder.window("first", x: 10, y: 10, width: 10, height: 10, order: 2),
                ]
            )
            .build()
        let script = ScriptExporter.generate(layout: layout, name: "x", format: .applescript)
        let first = script.range(of: "set position of window 1 of p to {10, 10}")
        let second = script.range(of: "set position of window 2 of p to {20, 20}")
        XCTAssertNotNil(first)
        XCTAssertNotNil(second)
        XCTAssertTrue(script.contains("set value of attribute \"AXFullScreen\" of window 2 of p to true"))
        XCTAssertFalse(script.contains("AXMinimized"))
        XCTAssertFalse(script.contains("set visible of p to false"))
        XCTAssertTrue(script.contains("if (count of windows of p) >= 2 then exit repeat"))
    }

    func testHiddenAppIsHiddenAndEveryWindowStepIsInTry() {
        let script = ScriptExporter.generate(layout: smallLayout, name: "s", format: .applescript)
        XCTAssertTrue(script.contains("set visible of p to false"))
        let lines = script.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
        for (index, line) in lines.enumerated() where line.hasPrefix("set position of window") {
            // Position, size and position again share one `try`; the first step is directly inside it.
            if lines[index - 1] != "try" && !lines[index - 1].hasPrefix("set size")
                && !lines[index - 1].hasPrefix("set position")
            {
                XCTFail("not inside try: \(line)")
            }
        }
        for (index, line) in lines.enumerated() where line.hasPrefix("set value of attribute") {
            XCTAssertEqual(lines[index - 1], "try", line)
            XCTAssertEqual(lines[index + 1], "end try", line)
        }
        XCTAssertEqual(lines.filter { $0 == "try" }.count, lines.filter { $0 == "end try" }.count)
        XCTAssertTrue(script.contains("set deadline to (current date) + 20"))
    }

    func testFramesAreRoundedToWholePoints() {
        let script = ScriptExporter.generate(layout: smallLayout, name: "s", format: .applescript)
        XCTAssertTrue(script.contains("set position of window 2 of p to {200, 150}"))
        let negative = LayoutBuilder.twoDisplays()
            .app(
                "B", bundleId: "b",
                windows: [
                    LayoutBuilder.window(
                        "w", x: 1612, y: -100.6, width: 1000, height: 700,
                        displayId: LayoutBuilder.sideDisplayId, displayOrigin: (1512, -200))
                ]
            )
            .build()
        XCTAssertTrue(
            ScriptExporter.generate(layout: negative, name: "n", format: .applescript)
                .contains("set position of window 1 of p to {1612, -101}"))
    }

    // MARK: Hostile strings

    func testHostileStringsNeverBreakOutOfTheirQuotesOrComments() throws {
        let layout = try loadFixture("hostile-strings")
        let zsh = ScriptExporter.generate(layout: layout, name: "hostile-strings", format: .zsh)
        XCTAssertTrue(zsh.contains("open -g -a '/Applications/It'\\''s \"odd\" $dir/App.app'"))
        let script = ScriptExporter.generate(layout: layout, name: "hostile-strings", format: .applescript)
        XCTAssertTrue(script.contains("quoted form of \"/Applications/It's \\\"odd\\\" $dir/App.app\""))
        for text in [zsh, script] {
            for line in text.components(separatedBy: "\n") {
                // Every line that mentions a title is a comment: the injected `$(rm -rf /)` is never code.
                if line.contains("rm -rf") {
                    let trimmed = line.trimmingCharacters(in: .whitespaces)
                    XCTAssertTrue(trimmed.hasPrefix("#") || trimmed.hasPrefix("--"), line)
                }
            }
        }
        // The heredoc delimiter appears exactly once as a closing line.
        XCTAssertEqual(zsh.components(separatedBy: "\n").filter { $0 == "MACSPACE_APPLESCRIPT" }.count, 1)
    }

    func testHostileCommentsFixtureKeepsEveryTitleInsideComments() throws {
        let layout = try loadFixture("hostile-comments")
        for format in ExportFormat.allCases {
            let script = ScriptExporter.generate(layout: layout, name: "hostile-comments", format: format)
            // The continuation character only survives inside quoted strings, never in a comment.
            for line in script.components(separatedBy: "\n") {
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                if trimmed.hasPrefix("#") || trimmed.hasPrefix("--") {
                    XCTAssertFalse(line.contains("\u{AC}"), line)
                }
            }
            XCTAssertFalse(script.contains("whose name is"), format.rawValue)
            // The injected delimiter line and command only ever appear inside a comment line.
            for line in script.components(separatedBy: "\n") where line.contains("touch /tmp/pwned") {
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                XCTAssertTrue(trimmed.hasPrefix("#") || trimmed.hasPrefix("--"), line)
            }
            XCTAssertTrue(script.contains("(*"), format.rawValue)
            XCTAssertTrue(script.contains("*)"), format.rawValue)
        }
        let zsh = ScriptExporter.generate(layout: layout, name: "hostile-comments", format: .zsh)
        XCTAssertEqual(zsh.components(separatedBy: "\n").filter { $0 == "MACSPACE_APPLESCRIPT" }.count, 1)
    }

    func testGenerationIsDeterministic() throws {
        let layout = try loadFixture("two-displays")
        for format in ExportFormat.allCases {
            XCTAssertEqual(
                ScriptExporter.generate(layout: layout, name: "d", format: format),
                ScriptExporter.generate(layout: layout, name: "d", format: format))
        }
    }

    // MARK: AC5: quoting

    func testShellQuoting() {
        XCTAssertEqual(ScriptQuoting.shell("plain"), "'plain'")
        XCTAssertEqual(ScriptQuoting.shell(""), "''")
        XCTAssertEqual(ScriptQuoting.shell("it's"), "'it'\\''s'")
        XCTAssertEqual(ScriptQuoting.shell("''"), "''\\'''\\'''")
        XCTAssertEqual(ScriptQuoting.shell("a\"b"), "'a\"b'")
        XCTAssertEqual(ScriptQuoting.shell("a\\b"), "'a\\b'")
        XCTAssertEqual(ScriptQuoting.shell("$HOME $(x)"), "'$HOME $(x)'")
        XCTAssertEqual(ScriptQuoting.shell("`date`"), "'`date`'")
        XCTAssertEqual(ScriptQuoting.shell("a\nb"), "'a\nb'")
        XCTAssertEqual(ScriptQuoting.shell("a\u{0}b"), "'ab'")
    }

    func testAppleScriptQuoting() {
        XCTAssertEqual(ScriptQuoting.appleScript("plain"), "\"plain\"")
        XCTAssertEqual(ScriptQuoting.appleScript(""), "\"\"")
        XCTAssertEqual(ScriptQuoting.appleScript("a\"b"), "\"a\\\"b\"")
        XCTAssertEqual(ScriptQuoting.appleScript("a\\b"), "\"a\\\\b\"")
        XCTAssertEqual(ScriptQuoting.appleScript("\\\""), "\"\\\\\\\"\"")
        XCTAssertEqual(ScriptQuoting.appleScript("it's"), "\"it's\"")
        XCTAssertEqual(ScriptQuoting.appleScript("$x `y`"), "\"$x `y`\"")
        XCTAssertEqual(ScriptQuoting.appleScript("a\nb\r\nc\td"), "\"a\\nb\\r\\nc\\td\"")
        XCTAssertEqual(ScriptQuoting.appleScript("a\u{1}b\u{7F}"), "\"ab\"")
        XCTAssertEqual(ScriptQuoting.appleScript("é中😀"), "\"é中😀\"")
    }

    func testCommentTextDropsControlCharactersAndLineBreaks() {
        XCTAssertEqual(ScriptQuoting.comment("a\nb\r\nc\td\u{1}e\u{2028}f\u{2029}g"), "abcdefg")
        XCTAssertEqual(ScriptQuoting.comment("keep $ ` ' \" \\ 😀"), "keep $ ` ' \" \\ 😀")
    }

    func testCommentTextDropsTheAppleScriptContinuationCharacter() {
        XCTAssertEqual(ScriptQuoting.comment("title\u{AC}"), "title")
        XCTAssertEqual(ScriptQuoting.comment("a\u{AC}b\u{AC}\u{AC}"), "ab")
    }

    // MARK: AC6: golden

    func testGoldenZsh() {
        XCTAssertEqual(
            ScriptExporter.generate(layout: smallLayout, name: "small", format: .zsh),
            #"""
            #!/bin/zsh
            # macspace export: zsh script generated by macspace 0.1.0
            # Layout: small
            # Captured: 2023-11-14T22:13:20Z
            #
            # Limitations:
            # - No display remapping: the saved absolute frames are used as they are.
            # - Windows are matched by order per app, not by title.
            # - Needs Accessibility and Automation (System Events) permission for the app that runs this script.
            # - Apps that are not installed are skipped.
            # - Apps saved without a bundle identifier are launched but their windows are not placed.
            # - Spaces are not handled.
            # - Minimized, full-screen and hidden states and the stacking order are best effort.

            # Safari
            open -g -b 'com.apple.Safari' 2>/dev/null \
                || open -g -a '/Applications/Safari.app' 2>/dev/null \
                || print -u2 -r -- 'macspace: could not launch Safari; skipped'
            # Notes
            open -g -b 'com.apple.Notes' 2>/dev/null \
                || print -u2 -r -- 'macspace: could not launch Notes; skipped'

            osascript <<'MACSPACE_APPLESCRIPT'
            set deadline to (current date) + 20

            -- Safari
            tell application "System Events"
                repeat
                    try
                        set p to first process whose bundle identifier is "com.apple.Safari"
                        if (count of windows of p) >= 2 then exit repeat
                    end try
                    if (current date) > deadline then exit repeat
                    delay 0.25
                end repeat
                try
                    set p to first process whose bundle identifier is "com.apple.Safari"
                    -- window 1: Apple
                    try
                        set position of window 1 of p to {100, 100}
                        set size of window 1 of p to {800, 600}
                        set position of window 1 of p to {100, 100}
                    end try
                    -- window 2: Say "hi"
                    try
                        set position of window 2 of p to {200, 150}
                        set size of window 2 of p to {640, 480}
                        set position of window 2 of p to {200, 150}
                    end try
                    try
                        set value of attribute "AXMinimized" of window 2 of p to true
                    end try
                end try
            end tell

            -- Notes
            tell application "System Events"
                repeat
                    try
                        set p to first process whose bundle identifier is "com.apple.Notes"
                        if (count of windows of p) >= 0 then exit repeat
                    end try
                    if (current date) > deadline then exit repeat
                    delay 0.25
                end repeat
                try
                    set p to first process whose bundle identifier is "com.apple.Notes"
                    try
                        set visible of p to false
                    end try
                end try
            end tell
            MACSPACE_APPLESCRIPT

            """#)
    }

    func testGoldenAppleScript() {
        XCTAssertEqual(
            ScriptExporter.generate(layout: smallLayout, name: "small", format: .applescript),
            #"""
            -- macspace export: AppleScript generated by macspace 0.1.0
            -- Layout: small
            -- Captured: 2023-11-14T22:13:20Z
            --
            -- Limitations:
            -- - No display remapping: the saved absolute frames are used as they are.
            -- - Windows are matched by order per app, not by title.
            -- - Needs Accessibility and Automation (System Events) permission for the app that runs this script.
            -- - Apps that are not installed are skipped.
            -- - Apps saved without a bundle identifier are launched but their windows are not placed.
            -- - Spaces are not handled.
            -- - Minimized, full-screen and hidden states and the stacking order are best effort.

            -- Safari
            try
                do shell script "/usr/bin/open -g -b " & quoted form of "com.apple.Safari"
            on error
                try
                    do shell script "/usr/bin/open -g -a " & quoted form of "/Applications/Safari.app"
                on error
                    log "macspace: could not launch Safari; skipped"
                end try
            end try
            -- Notes
            try
                do shell script "/usr/bin/open -g -b " & quoted form of "com.apple.Notes"
            on error
                log "macspace: could not launch Notes; skipped"
            end try

            set deadline to (current date) + 20

            -- Safari
            tell application "System Events"
                repeat
                    try
                        set p to first process whose bundle identifier is "com.apple.Safari"
                        if (count of windows of p) >= 2 then exit repeat
                    end try
                    if (current date) > deadline then exit repeat
                    delay 0.25
                end repeat
                try
                    set p to first process whose bundle identifier is "com.apple.Safari"
                    -- window 1: Apple
                    try
                        set position of window 1 of p to {100, 100}
                        set size of window 1 of p to {800, 600}
                        set position of window 1 of p to {100, 100}
                    end try
                    -- window 2: Say "hi"
                    try
                        set position of window 2 of p to {200, 150}
                        set size of window 2 of p to {640, 480}
                        set position of window 2 of p to {200, 150}
                    end try
                    try
                        set value of attribute "AXMinimized" of window 2 of p to true
                    end try
                end try
            end tell

            -- Notes
            tell application "System Events"
                repeat
                    try
                        set p to first process whose bundle identifier is "com.apple.Notes"
                        if (count of windows of p) >= 0 then exit repeat
                    end try
                    if (current date) > deadline then exit repeat
                    delay 0.25
                end repeat
                try
                    set p to first process whose bundle identifier is "com.apple.Notes"
                    try
                        set visible of p to false
                    end try
                end try
            end tell

            """#)
    }
}
