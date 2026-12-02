import Testing

@testable import PermafrostCore

@Suite struct MarkdownRendererTests {
    typealias Run = StyledText.Run
    typealias Paragraph = StyledText.Paragraph

    func render(_ paragraphs: [Paragraph]) -> String {
        MarkdownRenderer.render(StyledText(paragraphs: paragraphs))
    }

    @Test func emphasisWrapsTheTextAndKeepsSpacesOutside() {
        let paragraph = Paragraph(runs: [
            Run("plain "), Run("bold ", bold: true), Run("italic", italic: true), Run(" "),
            Run("both", bold: true, italic: true), Run(" "), Run("gone", strikethrough: true),
        ])
        #expect(render([paragraph]) == "plain **bold** *italic* ***both*** ~~gone~~")
    }

    @Test func adjacentRunsWithTheSameStyleMerge() {
        #expect(render([Paragraph(runs: [Run("a", bold: true), Run("b", bold: true)])]) == "**ab**")
    }

    @Test func linksWrapTheirStyledText() {
        let paragraph = Paragraph(runs: [
            Run("see "), Run("docs", bold: true, link: "https://example.com/a"),
            Run(" and "), Run("this", link: "https://example.com/a b (1)"),
        ])
        #expect(
            render([paragraph])
                == "see [**docs**](https://example.com/a) and [this](<https://example.com/a b (1)>)")
    }

    @Test func literalMarkdownCharactersAreEscaped() {
        let paragraph = Paragraph(runs: [Run(#"a*b_c [x](y) <tag> `t` ~s~ back\slash"#)])
        #expect(render([paragraph]) == #"a\*b\_c \[x\](y) \<tag\> \`t\` \~s\~ back\\slash"#)
    }

    @Test func entityLookalikesStayLiteral() {
        #expect(render([Paragraph(runs: [Run("a &amp; b &#123; c & d")])]) == #"a \&amp; b \&#123; c & d"#)
    }

    @Test func lineStartsThatWouldBecomeSyntaxAreEscaped() {
        #expect(render([Paragraph(runs: [Run("# not a heading")])]) == ##"\# not a heading"##)
        #expect(render([Paragraph(runs: [Run("- not a list")])]) == #"\- not a list"#)
        #expect(render([Paragraph(runs: [Run("+ nor this")])]) == #"\+ nor this"#)
        #expect(render([Paragraph(runs: [Run("1. not ordered")])]) == #"1\. not ordered"#)
        #expect(render([Paragraph(runs: [Run("2024) year")])]) == #"2024\) year"#)
        #expect(render([Paragraph(runs: [Run("a - b, 1. c")])]) == "a - b, 1. c")
    }

    @Test func leadingIndentationIsDroppedSoItNeverBecomesACodeBlock() {
        #expect(render([Paragraph(runs: [Run("\t    indented")])]) == "indented")
        #expect(render([Paragraph(runs: [Run("    - dash")])]) == #"\- dash"#)
    }

    @Test func paragraphsAreSeparatedByBlankLinesAndEmptyOnesDropped() {
        let output = render([
            Paragraph(runs: [Run("one")]), Paragraph(runs: []), Paragraph(runs: [Run("  ")]),
            Paragraph(runs: [Run("two")]),
        ])
        #expect(output == "one\n\ntwo")
    }

    @Test func lineSeparatorsBecomeHardBreaks() {
        #expect(render([Paragraph(runs: [Run("a\u{2028}# b")])]) == "a\\\n\\# b")
    }

    @Test func listsRenderWithMarkersNumbersAndNesting() {
        let output = render([
            Paragraph(runs: [Run("intro")]),
            Paragraph(runs: [Run("apple")], list: .init(level: 0)),
            Paragraph(runs: [Run("first")], list: .init(level: 1, number: 1)),
            Paragraph(runs: [Run("second", bold: true)], list: .init(level: 1, number: 2)),
            Paragraph(runs: [Run("pear")], list: .init(level: 0)),
            Paragraph(runs: [Run("after")]),
        ])
        #expect(
            output == """
                intro

                - apple
                    1. first
                    2. **second**
                - pear

                after
                """)
    }

    @Test func listItemTextThatLooksLikeAMarkerIsEscaped() {
        #expect(render([Paragraph(runs: [Run("- dash")], list: .init(level: 0))]) == #"- \- dash"#)
    }

    @Test func monospaceInsideAParagraphIsInlineCode() {
        let paragraph = Paragraph(runs: [
            Run("call "), Run("run(*args)", monospace: true), Run(" or "),
            Run("a`b", monospace: true), Run(" or "), Run("`x`", monospace: true),
        ])
        #expect(render([paragraph]) == "call `run(*args)` or ``a`b`` or `` `x` ``")
    }

    @Test func allMonospaceParagraphsBecomeOneFencedBlock() {
        let output = render([
            Paragraph(runs: [Run("Example:")]),
            Paragraph(runs: [Run("let a = 1  // *not* emphasis", monospace: true)]),
            Paragraph(runs: []),
            Paragraph(runs: [Run("let b = 2", monospace: true)]),
            Paragraph(runs: []),
            Paragraph(runs: [Run("Done.")]),
        ])
        #expect(
            output == """
                Example:

                ```
                let a = 1  // *not* emphasis

                let b = 2
                ```

                Done.
                """)
    }

    @Test func anEditorCopyThatIsEntirelyMonospaceIsOneCodeBlock() {
        let lines = ["func f() {", "    # keep", "", "    return 1", "}"]
        let paragraphs = lines.map { Paragraph(runs: $0.isEmpty ? [] : [Run($0, monospace: true)]) }
        #expect(render(paragraphs) == "```\n" + lines.joined(separator: "\n") + "\n```")
    }

    @Test func codeBlockFenceOutgrowsBackticksInTheCode() {
        let output = render([Paragraph(runs: [Run("```swift", monospace: true)])])
        #expect(output == "````\n```swift\n````")
    }

    @Test func monospaceListItemsStayListItems() {
        #expect(
            render([Paragraph(runs: [Run("cmd", monospace: true)], list: .init(level: 0))])
                == "- `cmd`")
    }
}
