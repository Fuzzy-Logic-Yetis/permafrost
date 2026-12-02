import AppKit
import PermafrostCore

/// Reads an item's RTF (`richData`) into `StyledText` for Markdown output (ADR-030 point 9).
/// Lives in the app target because RTF reading needs AppKit; the rendering itself is in
/// `PermafrostCore` (`MarkdownRenderer`).
///
/// What it keeps: bold, italic, strikethrough, fixed-pitch fonts (code), links, and list
/// items with their nesting level and number. AppKit drops RTF list marker text when it
/// reads, and reports lists and table cells as paragraph structure (checked 2026-12-02).
/// Table rows flatten to one paragraph, cells joined by " | ". Attachments are dropped.
enum RichTextReader {
    static func styledText(fromRTF rtf: Data) -> StyledText? {
        guard
            let attributed = try? NSAttributedString(
                data: rtf, options: [.documentType: NSAttributedString.DocumentType.rtf],
                documentAttributes: nil),
            attributed.length > 0
        else { return nil }
        return styledText(from: attributed)
    }

    static func styledText(from attributed: NSAttributedString) -> StyledText {
        let string = attributed.string as NSString
        var paragraphs: [StyledText.Paragraph] = []
        var currentRow: (table: NSTextTable, row: Int)?

        string.enumerateSubstrings(
            in: NSRange(location: 0, length: string.length), options: [.byParagraphs, .substringNotRequired]
        ) { _, range, _, _ in
            let style =
                range.length > 0
                ? attributed.attribute(.paragraphStyle, at: range.location, effectiveRange: nil)
                    as? NSParagraphStyle : nil
            let runs = Self.runs(in: attributed, range: range)

            if let cell = style?.textBlocks.lazy.compactMap({ $0 as? NSTextTableBlock }).first {
                if let row = currentRow, row.table === cell.table, row.row == cell.startingRow,
                    !paragraphs.isEmpty
                {
                    paragraphs[paragraphs.count - 1].runs.append(StyledText.Run(" | "))
                    paragraphs[paragraphs.count - 1].runs.append(contentsOf: runs)
                } else {
                    paragraphs.append(StyledText.Paragraph(runs: runs))
                }
                currentRow = (cell.table, cell.startingRow)
                return
            }
            currentRow = nil

            var listItem: StyledText.ListItem?
            if let lists = style?.textLists, let innermost = lists.last {
                let number =
                    Self.isOrdered(innermost)
                    ? attributed.itemNumber(in: innermost, at: range.location) : nil
                listItem = StyledText.ListItem(level: lists.count - 1, number: number)
            }
            paragraphs.append(StyledText.Paragraph(runs: runs, list: listItem))
        }
        return StyledText(paragraphs: paragraphs)
    }

    private static func runs(in attributed: NSAttributedString, range: NSRange) -> [StyledText.Run] {
        guard range.length > 0 else { return [] }
        let string = attributed.string as NSString
        var runs: [StyledText.Run] = []
        attributed.enumerateAttributes(in: range) { attributes, runRange, _ in
            let text = string.substring(with: runRange)
                .replacingOccurrences(of: "\u{FFFC}", with: "")  // attachments
            guard !text.isEmpty else { return }
            let font = attributes[.font] as? NSFont
            let traits = font?.fontDescriptor.symbolicTraits ?? []
            let strike = (attributes[.strikethroughStyle] as? Int ?? 0) != 0
            let link: String? =
                switch attributes[.link] {
                case let url as URL: url.absoluteString
                case let string as String: string
                default: nil
                }
            runs.append(
                StyledText.Run(
                    text, bold: traits.contains(.bold), italic: traits.contains(.italic),
                    strikethrough: strike,
                    monospace: font?.isFixedPitch == true || traits.contains(.monoSpace),
                    link: link))
        }
        return runs
    }

    private static func isOrdered(_ list: NSTextList) -> Bool {
        let bullets: Set<NSTextList.MarkerFormat> = [
            .box, .check, .circle, .diamond, .disc, .hyphen, .square,
        ]
        return !bullets.contains(list.markerFormat)
    }
}
