import Foundation

/// Renders `StyledText` as CommonMark (plus `~~strikethrough~~`), per ADR-030 point 9.
///
/// - Paragraphs are separated by a blank line; consecutive list items by a single newline.
/// - A paragraph that is entirely monospace, or a run of them (blank lines in between
///   included), becomes one fenced code block: the shape of a copy from Xcode, VS Code or
///   Terminal. A monospace run inside a proportional paragraph becomes inline code.
/// - Literal text is escaped so it can't turn into Markdown syntax by accident.
/// - Empty paragraphs outside code blocks are dropped; Markdown has no empty paragraph.
public enum MarkdownRenderer {
    public static func render(_ document: StyledText) -> String {
        let paragraphs = document.paragraphs
        var blocks: [(text: String, isListItem: Bool)] = []
        var index = 0
        while index < paragraphs.count {
            let paragraph = paragraphs[index]
            if paragraph.list == nil, isAllMonospace(paragraph) {
                var end = index
                var next = index + 1
                while next < paragraphs.count, paragraphs[next].list == nil,
                    isAllMonospace(paragraphs[next]) || isBlank(paragraphs[next])
                {
                    if !isBlank(paragraphs[next]) { end = next }
                    next += 1
                }
                let lines = paragraphs[index...end].map { lineText($0.plainText) }
                blocks.append((codeBlock(lines), false))
                index = end + 1
                continue
            }
            if !isBlank(paragraph) {
                blocks.append((renderParagraph(paragraph), paragraph.list != nil))
            }
            index += 1
        }

        var output = ""
        for (position, block) in blocks.enumerated() {
            if position > 0 {
                output += block.isListItem && blocks[position - 1].isListItem ? "\n" : "\n\n"
            }
            output += block.text
        }
        return output
    }

    // MARK: Blocks

    private static func isBlank(_ paragraph: StyledText.Paragraph) -> Bool {
        paragraph.plainText.allSatisfy(\.isWhitespace)
    }

    private static func isAllMonospace(_ paragraph: StyledText.Paragraph) -> Bool {
        let visible = paragraph.runs.filter { !$0.text.allSatisfy(\.isWhitespace) }
        return !visible.isEmpty && visible.allSatisfy(\.monospace)
    }

    /// Line separators (U+2028) inside a paragraph are line breaks within it.
    private static func lineText(_ text: String) -> String {
        text.replacingOccurrences(of: "\u{2028}", with: "\n")
    }

    private static func codeBlock(_ lines: [String]) -> String {
        let body = lines.joined(separator: "\n")
        let fence = String(repeating: "`", count: max(3, longestBacktickRun(in: body) + 1))
        return fence + "\n" + body + "\n" + fence
    }

    private static func renderParagraph(_ paragraph: StyledText.Paragraph) -> String {
        let inline = merged(paragraph.runs).map(renderRun).joined()
        let lines = lineText(inline).components(separatedBy: "\n")
        // A hard line break is a trailing backslash; each new line is escaped like a first one.
        let body = lines.map(escapeLineStart).joined(separator: "\\\n")
        guard let list = paragraph.list else { return body }
        let indent = String(repeating: " ", count: 4 * max(0, list.level))
        let marker = list.number.map { "\($0). " } ?? "- "
        let continuation = "\n" + indent + String(repeating: " ", count: marker.count)
        return indent + marker + body.replacingOccurrences(of: "\n", with: continuation)
    }

    // MARK: Inline

    /// Adjacent runs with the same style render as one, so `**a****b**` never happens.
    private static func merged(_ runs: [StyledText.Run]) -> [StyledText.Run] {
        var result: [StyledText.Run] = []
        for run in runs where !run.text.isEmpty {
            if let last = result.last, last.hasSameStyle(as: run) {
                result[result.count - 1].text += run.text
            } else {
                result.append(run)
            }
        }
        return result
    }

    private static func renderRun(_ run: StyledText.Run) -> String {
        // Emphasis markers can't sit next to whitespace (CommonMark flanking rules), so
        // leading and trailing whitespace stays outside them.
        let leading = String(run.text.prefix(while: \.isWhitespace))
        guard leading.count < run.text.count else { return run.text }
        let trailing = String(run.text.reversed().prefix(while: \.isWhitespace).reversed())
        let core = String(run.text.dropFirst(leading.count).dropLast(trailing.count))

        var text = run.monospace ? inlineCode(core) : escape(core)
        if run.strikethrough { text = "~~\(text)~~" }
        if run.italic { text = "*\(text)*" }
        if run.bold { text = "**\(text)**" }
        if let link = run.link { text = "[\(text)](\(linkDestination(link)))" }
        return leading + text + trailing
    }

    private static func inlineCode(_ text: String) -> String {
        let fence = String(repeating: "`", count: longestBacktickRun(in: text) + 1)
        let padded = text.hasPrefix("`") || text.hasSuffix("`") ? " \(text) " : text
        return fence + padded + fence
    }

    private static func linkDestination(_ link: String) -> String {
        let encoded = link.replacingOccurrences(of: "<", with: "%3C")
            .replacingOccurrences(of: ">", with: "%3E")
        let needsBrackets = encoded.contains { $0 == " " || $0 == "(" || $0 == ")" }
        return needsBrackets ? "<\(encoded)>" : encoded
    }

    // MARK: Escaping

    /// Characters that mean something anywhere in a line.
    private static let inlineSpecials: Set<Character> = ["\\", "`", "*", "_", "[", "]", "<", ">", "~"]

    private static func escape(_ text: String) -> String {
        var result = ""
        result.reserveCapacity(text.count)
        for character in text {
            if inlineSpecials.contains(character) { result.append("\\") }
            result.append(character)
        }
        // `&amp;` or `&#123;` would render as the character it names; `\&` keeps it literal.
        return result.replacing(#/&(?=#?[A-Za-z0-9]+;)/#, with: "\\&")
    }

    /// Drops leading spaces and tabs (Markdown would read four of them as a code block and
    /// ignores fewer), then escapes text that would start a heading, list, quote or rule.
    private static func escapeLineStart(_ line: String) -> String {
        let trimmed = String(line.drop(while: { $0 == " " || $0 == "\t" }))
        guard let first = trimmed.first else { return trimmed }
        if "#+-=".contains(first) { return "\\" + trimmed }
        let digits = trimmed.prefix(while: \.isASCIIDigit)
        if !digits.isEmpty, let after = trimmed.dropFirst(digits.count).first, after == "." || after == ")" {
            return digits + "\\" + trimmed.dropFirst(digits.count)
        }
        return trimmed
    }

    private static func longestBacktickRun(in text: String) -> Int {
        var longest = 0
        var current = 0
        for character in text {
            current = character == "`" ? current + 1 : 0
            longest = max(longest, current)
        }
        return longest
    }
}

extension Character {
    fileprivate var isASCIIDigit: Bool { isASCII && isNumber }
}
