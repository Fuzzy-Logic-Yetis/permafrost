import Foundation

/// The "Paste as…" actions (ADR-030). Each one turns the selected item's text into what
/// gets pasted; the stored item never changes. The panel shows `available(for:)` in this
/// order and runs `apply(to:)` at paste time.
public enum PasteTransform: String, CaseIterable, Sendable {
    case plainText
    case markdown
    case jsonFormatted
    case jsonCompact
    case trimmed
    case lowercase
    case uppercase

    public var title: String {
        switch self {
        case .plainText: "Plain text"
        case .markdown: "Markdown"
        case .jsonFormatted: "JSON, formatted"
        case .jsonCompact: "JSON, compact"
        case .trimmed: "Trimmed"
        case .lowercase: "lowercase"
        case .uppercase: "UPPERCASE"
        }
    }

    /// The letter that picks this action while the menu is open (ADR-030 table).
    public var key: Character {
        switch self {
        case .plainText: "p"
        case .markdown: "m"
        case .jsonFormatted: "j"
        case .jsonCompact: "c"
        case .trimmed: "t"
        case .lowercase: "l"
        case .uppercase: "u"
        }
    }

    /// Larger rich data is never offered for Markdown: reading RTF runs on the main actor
    /// at paste time, and a huge document would stall the panel.
    public static let maxRichDataBytes = 1_000_000

    /// The actions that apply to `item`. Image items get none (`⌘⏎` pastes them normally).
    /// Concealed items get Plain text only, so no other action ever handles decrypted text
    /// (ADR-030 point 5). Call this when the menu opens, not on every selection change:
    /// the JSON check parses up to `JSONReformatter.maxBytes`.
    public static func available(for item: ClipboardItem) -> [PasteTransform] {
        guard item.kind == .text else { return [] }
        if item.isConcealed { return [.plainText] }
        guard let text = item.text else { return [] }
        return allCases.filter {
            $0 == .markdown
                ? (item.richData.map { $0.count <= maxRichDataBytes } ?? false)
                : $0.applies(to: text)
        }
    }

    /// The text to paste, or nil when this action doesn't apply to `text`. Markdown is
    /// always nil here: it is rendered from the item's rich data (`MarkdownRenderer`).
    public func apply(to text: String) -> String? {
        guard applies(to: text) else { return nil }
        switch self {
        case .plainText: return text
        case .markdown: return nil
        case .jsonFormatted: return JSONReformatter.reformat(text, style: .formatted)
        case .jsonCompact: return JSONReformatter.reformat(text, style: .compact)
        case .trimmed: return Self.trim(text)
        case .lowercase: return text.lowercased()
        case .uppercase: return text.uppercased()
        }
    }

    private func applies(to text: String) -> Bool {
        switch self {
        case .plainText: true
        // Rendered from the item's rich data, which `apply(to:)` doesn't see;
        // `available(for:)` offers it whenever the item has rich data.
        case .markdown: false
        case .jsonFormatted, .jsonCompact: JSONReformatter.isContainer(text)
        case .trimmed: Self.trim(text) != text
        // "Has cased letters" (ADR-030), so the pair is offered together.
        case .lowercase, .uppercase: text.lowercased() != text.uppercased()
        }
    }

    private static func trim(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
