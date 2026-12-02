import Foundation

/// Re-indents or compacts JSON text without parsing it into values (ADR-030 point 8).
///
/// A round trip through `JSONSerialization` would reorder object keys and rewrite number
/// literals (large integers and decimals become `Double`). Walking the token stream and only
/// changing whitespace outside strings keeps every key, string and number exactly as copied.
/// Validity is checked by a small strict RFC 8259 validator rather than `JSONSerialization`,
/// which accepts some invalid JSON (a trailing comma) and rejects some valid JSON (`1e400`).
public enum JSONReformatter {
    public enum Style: Sendable {
        /// Two-space indent, one member or element per line, `"key": value`.
        case formatted
        /// No whitespace outside strings.
        case compact
    }

    /// Larger text is never offered for JSON actions, so opening the menu stays cheap.
    public static let maxBytes = 1_000_000

    /// True when the trimmed text is a JSON object or array no larger than `maxBytes`.
    /// Bare scalars (`42`, `"text"`, `true`) are not offered: formatting them changes nothing.
    public static func isContainer(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let first = trimmed.utf8.first, first == .openBrace || first == .openBracket
        else { return false }
        guard trimmed.utf8.count <= maxBytes else { return false }
        var validator = Validator(bytes: Array(trimmed.utf8))
        return validator.isValidDocument()
    }

    /// Nesting deeper than this is rejected rather than risking deep recursion.
    static let maxDepth = 512

    /// The reformatted text, or nil when `isContainer(text)` is false.
    public static func reformat(_ text: String, style: Style) -> String? {
        guard isContainer(text) else { return nil }
        let bytes = Array(text.trimmingCharacters(in: .whitespacesAndNewlines).utf8)
        var out: [UInt8] = []
        out.reserveCapacity(bytes.count + bytes.count / 4)
        var depth = 0
        var index = 0

        func newline() {
            guard style == .formatted else { return }
            out.append(.newline)
            out.append(contentsOf: repeatElement(UInt8.space, count: depth * 2))
        }

        while index < bytes.count {
            let byte = bytes[index]
            switch byte {
            case .quote:
                // Copy the string verbatim, escapes included.
                out.append(byte)
                index += 1
                while index < bytes.count {
                    let character = bytes[index]
                    out.append(character)
                    index += 1
                    if character == .backslash, index < bytes.count {
                        out.append(bytes[index])
                        index += 1
                    } else if character == .quote {
                        break
                    }
                }
                continue
            case .space, .tab, .newline, .carriageReturn:
                break
            case .openBrace, .openBracket:
                let close: UInt8 = byte == .openBrace ? .closeBrace : .closeBracket
                var next = index + 1
                while next < bytes.count, bytes[next].isJSONWhitespace { next += 1 }
                out.append(byte)
                if next < bytes.count, bytes[next] == close {
                    out.append(close)  // empty container stays `{}` / `[]`
                    index = next
                } else {
                    depth += 1
                    newline()
                }
            case .closeBrace, .closeBracket:
                depth -= 1
                newline()
                out.append(byte)
            case .comma:
                out.append(byte)
                newline()
            case .colon:
                out.append(byte)
                if style == .formatted { out.append(.space) }
            default:
                out.append(byte)  // numbers, true, false, null: copied as typed
            }
            index += 1
        }
        return String(decoding: out, as: UTF8.self)
    }
}

/// Recursive-descent check of the JSON grammar (RFC 8259). It only answers "is this valid";
/// `reformat` relies on that to treat the bytes as a well-formed token stream.
private struct Validator {
    let bytes: [UInt8]
    var index = 0

    mutating func isValidDocument() -> Bool {
        guard value(depth: 0) else { return false }
        skipWhitespace()
        return index == bytes.count
    }

    private var current: UInt8? { index < bytes.count ? bytes[index] : nil }

    private mutating func skipWhitespace() {
        while let byte = current, byte.isJSONWhitespace { index += 1 }
    }

    private mutating func value(depth: Int) -> Bool {
        skipWhitespace()
        switch current {
        case .openBrace?: return container(isObject: true, depth: depth)
        case .openBracket?: return container(isObject: false, depth: depth)
        case .quote?: return string()
        case UInt8(ascii: "t")?: return literal("true")
        case UInt8(ascii: "f")?: return literal("false")
        case UInt8(ascii: "n")?: return literal("null")
        case let byte? where byte == UInt8(ascii: "-") || byte.isDigit: return number()
        default: return false
        }
    }

    private mutating func member(depth: Int) -> Bool {
        skipWhitespace()
        guard current == .quote, string() else { return false }
        skipWhitespace()
        guard current == .colon else { return false }
        index += 1
        return value(depth: depth)
    }

    private mutating func container(isObject: Bool, depth: Int) -> Bool {
        guard depth < JSONReformatter.maxDepth else { return false }
        let close: UInt8 = isObject ? .closeBrace : .closeBracket
        index += 1
        skipWhitespace()
        if current == close {
            index += 1
            return true
        }
        while true {
            guard isObject ? member(depth: depth + 1) : value(depth: depth + 1) else { return false }
            skipWhitespace()
            switch current {
            case .comma?: index += 1
            case close?:
                index += 1
                return true
            default: return false
            }
        }
    }

    private mutating func string() -> Bool {
        index += 1  // opening quote
        while let byte = current {
            index += 1
            switch byte {
            case .quote: return true
            case .backslash:
                guard let escaped = current else { return false }
                index += 1
                if escaped == UInt8(ascii: "u") {
                    for _ in 0..<4 {
                        guard let hex = current, hex.isHexDigit else { return false }
                        index += 1
                    }
                } else if !Array(#""\/bfnrt"#.utf8).contains(escaped) {
                    return false
                }
            case ..<0x20: return false  // control characters must be escaped
            default: break
            }
        }
        return false
    }

    private mutating func number() -> Bool {
        if current == UInt8(ascii: "-") { index += 1 }
        if current == UInt8(ascii: "0") {
            index += 1
        } else {
            guard digits() else { return false }
        }
        if current == UInt8(ascii: ".") {
            index += 1
            guard digits() else { return false }
        }
        if current == UInt8(ascii: "e") || current == UInt8(ascii: "E") {
            index += 1
            if current == UInt8(ascii: "+") || current == UInt8(ascii: "-") { index += 1 }
            guard digits() else { return false }
        }
        return true
    }

    /// One or more digits.
    private mutating func digits() -> Bool {
        let start = index
        while let byte = current, byte.isDigit { index += 1 }
        return index > start
    }

    private mutating func literal(_ word: String) -> Bool {
        for expected in word.utf8 {
            guard current == expected else { return false }
            index += 1
        }
        return true
    }
}

extension UInt8 {
    fileprivate static let quote = UInt8(ascii: "\"")
    fileprivate static let backslash = UInt8(ascii: "\\")
    fileprivate static let openBrace = UInt8(ascii: "{")
    fileprivate static let closeBrace = UInt8(ascii: "}")
    fileprivate static let openBracket = UInt8(ascii: "[")
    fileprivate static let closeBracket = UInt8(ascii: "]")
    fileprivate static let comma = UInt8(ascii: ",")
    fileprivate static let colon = UInt8(ascii: ":")
    fileprivate static let space = UInt8(ascii: " ")
    fileprivate static let tab = UInt8(ascii: "\t")
    fileprivate static let newline = UInt8(ascii: "\n")
    fileprivate static let carriageReturn = UInt8(ascii: "\r")

    fileprivate var isDigit: Bool { self >= UInt8(ascii: "0") && self <= UInt8(ascii: "9") }

    fileprivate var isHexDigit: Bool {
        isDigit || (self >= UInt8(ascii: "a") && self <= UInt8(ascii: "f"))
            || (self >= UInt8(ascii: "A") && self <= UInt8(ascii: "F"))
    }

    fileprivate var isJSONWhitespace: Bool {
        self == .space || self == .tab || self == .newline || self == .carriageReturn
    }
}
