import Foundation

/// Quoting rules for generated scripts. Everything that comes from a layout (names, ids, paths, titles) goes
/// through one of these three functions before it is written into a script.
public enum ScriptQuoting {
    /// A zsh single-quoted string. Inside single quotes nothing is special, so only `'` needs care:
    /// it closes the string, adds an escaped quote and reopens it (`'` becomes `'\''`). NUL cannot appear in a
    /// shell word and is dropped.
    public static func shell(_ text: String) -> String {
        let cleaned = text.replacingOccurrences(of: "\u{0}", with: "")
        return "'" + cleaned.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    /// An AppleScript string literal, including the surrounding double quotes. Escapes `\` and `"`, writes
    /// line breaks and tabs as `\n`, `\r` and `\t`, and drops other control characters. The result is always
    /// one physical line.
    public static func appleScript(_ text: String) -> String {
        var result = "\""
        for scalar in text.unicodeScalars {
            switch scalar {
            case "\\": result += "\\\\"
            case "\"": result += "\\\""
            case "\n": result += "\\n"
            case "\r": result += "\\r"
            case "\t": result += "\\t"
            default:
                if !isControl(scalar) { result.unicodeScalars.append(scalar) }
            }
        }
        return result + "\""
    }

    /// Text for a comment line (`#` or `--`): control characters and line breaks are removed, so a title can
    /// never end the comment or start a new line of code. The AppleScript line-continuation character `¬`
    /// (U+00AC) is removed too, so it cannot join a comment to the next line.
    public static func comment(_ text: String) -> String {
        var result = String.UnicodeScalarView()
        for scalar in text.unicodeScalars where !isControl(scalar) && scalar.value != 0xAC {
            result.append(scalar)
        }
        return String(result)
    }

    private static func isControl(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.properties.generalCategory {
        case .control, .lineSeparator, .paragraphSeparator:
            return true
        default:
            return false
        }
    }
}
