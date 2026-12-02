import Foundation

/// Rich text reduced to what Markdown can express (ADR-030 point 9). The app target builds
/// this from an item's RTF (`RichTextReader`), because reading RTF needs AppKit and
/// `PermafrostCore` must not import it. `MarkdownRenderer` turns it into Markdown.
public struct StyledText: Equatable, Sendable {
    public var paragraphs: [Paragraph]

    public init(paragraphs: [Paragraph]) {
        self.paragraphs = paragraphs
    }

    public struct Paragraph: Equatable, Sendable {
        public var runs: [Run]
        /// Set when the paragraph is a list item.
        public var list: ListItem?

        public init(runs: [Run], list: ListItem? = nil) {
            self.runs = runs
            self.list = list
        }

        /// The paragraph's text with no styling.
        public var plainText: String { runs.map(\.text).joined() }
    }

    public struct ListItem: Equatable, Sendable {
        /// 0 for a top-level item, 1 for an item nested one level, and so on.
        public var level: Int
        /// The item's number in an ordered list; nil for a bulleted list.
        public var number: Int?

        public init(level: Int, number: Int? = nil) {
            self.level = level
            self.number = number
        }
    }

    public struct Run: Equatable, Sendable {
        public var text: String
        public var bold = false
        public var italic = false
        public var strikethrough = false
        /// From a fixed-pitch font: inline code, or a code block when a whole paragraph is.
        public var monospace = false
        public var link: String?

        public init(
            _ text: String, bold: Bool = false, italic: Bool = false,
            strikethrough: Bool = false, monospace: Bool = false, link: String? = nil
        ) {
            self.text = text
            self.bold = bold
            self.italic = italic
            self.strikethrough = strikethrough
            self.monospace = monospace
            self.link = link
        }

        func hasSameStyle(as other: Run) -> Bool {
            bold == other.bold && italic == other.italic && strikethrough == other.strikethrough
                && monospace == other.monospace && link == other.link
        }
    }
}
