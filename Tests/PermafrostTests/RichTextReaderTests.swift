import AppKit
import PermafrostCore
import Testing

@testable import Permafrost

/// RTF fixtures are made the way real copies arrive: browser HTML through the same
/// `HTMLRichTextConverter` capture uses (ADR-019), or an attributed string written as RTF
/// the way TextEdit, Notes and Word put it on the pasteboard. Each is read back through
/// `RichTextReader` and rendered, so these cover the whole RTF → Markdown path.
@Suite struct RichTextReaderTests {
    func markdown(fromHTML html: String) throws -> String {
        let rtf = try #require(HTMLRichTextConverter().rtfData(fromHTML: Data(html.utf8)))
        return try markdown(fromRTF: rtf)
    }

    func markdown(fromRTF rtf: Data) throws -> String {
        MarkdownRenderer.render(try #require(RichTextReader.styledText(fromRTF: rtf)))
    }

    func rtf(_ attributed: NSAttributedString) throws -> Data {
        try attributed.data(
            from: NSRange(location: 0, length: attributed.length),
            documentAttributes: [.documentType: NSAttributedString.DocumentType.rtf])
    }

    @Test func browserCopyKeepsEmphasisLinksAndInlineCode() throws {
        let output = try markdown(
            fromHTML: "<p>Use <b>bold</b>, <i>italic</i>, <s>old</s>, <code>x = 1</code> and "
                + "<a href='https://example.com/docs'>the docs</a>.</p>")
        #expect(
            output
                == "Use **bold**, *italic*, ~~old~~, `x = 1` and [the docs](https://example.com/docs).")
    }

    @Test func browserListsKeepNestingAndNumbers() throws {
        let output = try markdown(
            fromHTML: "<ul><li>tea</li><li>coffee<ol><li>grind</li><li>brew</li></ol></li></ul>")
        #expect(
            output == """
                - tea
                - coffee
                    1. grind
                    2. brew
                """)
    }

    @Test func browserTablesFlattenToOneLinePerRow() throws {
        let output = try markdown(
            fromHTML: "<table><tr><td>Name</td><td>Size</td></tr><tr><td>a</td><td>1</td></tr></table>")
        #expect(output == "Name | Size\n\na | 1")
    }

    @Test func browserPreformattedTextIsAFencedBlock() throws {
        let output = try markdown(fromHTML: "<p>Run:</p><pre>make\n\nmake test</pre>")
        #expect(output == "Run:\n\n```\nmake\n\nmake test\n```")
    }

    @Test func anAllMonospaceEditorCopyIsOneCodeBlock() throws {
        let font = try #require(NSFont(name: "Menlo-Regular", size: 12))
        let code = "struct A {\n    var b = \"*c*\"\n}"
        let output = try markdown(fromRTF: rtf(NSAttributedString(string: code, attributes: [.font: font])))
        #expect(output == "```\n\(code)\n```")
    }

    @Test func textEditStyleListsDropTheirMarkerText() throws {
        let bullets = NSTextList(markerFormat: .disc, options: 0)
        let numbers = NSTextList(markerFormat: .decimal, options: 0)
        let document = NSMutableAttributedString()
        let font = NSFont.systemFont(ofSize: 12)
        func item(_ text: String, lists: [NSTextList], number: Int) {
            let style = NSMutableParagraphStyle()
            style.textLists = lists
            let marker = lists.last!.marker(forItemNumber: number)
            document.append(
                NSAttributedString(
                    string: "\t\(marker)\t\(text)\n", attributes: [.font: font, .paragraphStyle: style]))
        }
        item("One", lists: [bullets], number: 1)
        item("Sub", lists: [bullets, numbers], number: 1)
        item("Two", lists: [bullets], number: 2)
        #expect(try markdown(fromRTF: rtf(document)) == "- One\n    1. Sub\n- Two")
    }

    /// macOS 15 keeps list marker text when reading RTF; newer releases drop it. Build the
    /// macOS 15 shape directly so both are covered on any machine.
    @Test func listMarkerTextIsStrippedWhenPresent() {
        let bullets = NSTextList(markerFormat: .disc, options: 0)
        let numbers = NSTextList(markerFormat: .decimal, options: 0)
        let document = NSMutableAttributedString()
        func item(_ text: String, lists: [NSTextList]) {
            let style = NSMutableParagraphStyle()
            style.textLists = lists
            document.append(NSAttributedString(string: text, attributes: [.paragraphStyle: style]))
        }
        item("\t•\tOne\n", lists: [bullets])
        item("\t1.\tSub\n", lists: [bullets, numbers])
        item("\t•\t\tindented\n", lists: [bullets])
        item("No marker\n", lists: [bullets])
        item("\tlone tab", lists: [])
        let output = MarkdownRenderer.render(RichTextReader.styledText(from: document))
        #expect(output == "- One\n    1. Sub\n- indented\n- No marker\n\nlone tab")
    }

    @Test func emptyDataGivesNil() {
        #expect(RichTextReader.styledText(fromRTF: Data()) == nil)
    }
}
