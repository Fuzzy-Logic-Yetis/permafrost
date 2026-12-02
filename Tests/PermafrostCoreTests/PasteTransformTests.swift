import Foundation
import Testing

@testable import PermafrostCore

@Suite struct PasteTransformTests {
    let now = Date(timeIntervalSince1970: 2_000_000_000)

    func textItem(_ text: String?, rich: Bool = false, concealed: Bool = false) -> ClipboardItem {
        ClipboardItem(
            contentHash: "h", kind: .text, text: text, richData: rich ? Data([1]) : nil,
            createdAt: now, lastUsedAt: now, isConcealed: concealed)
    }

    // MARK: Availability (ADR-030 table)

    @Test func plainLowercaseTextOffersPlainTextAndTheCasePair() {
        #expect(PasteTransform.available(for: textItem("hello")) == [.plainText, .lowercase, .uppercase])
    }

    @Test func textWithNoCasedLettersOffersOnlyPlainText() {
        #expect(PasteTransform.available(for: textItem("12 + 34 = 46")) == [.plainText])
    }

    @Test func surroundingWhitespaceOffersTrimmed() {
        #expect(PasteTransform.available(for: textItem("  42\n")) == [.plainText, .trimmed])
    }

    @Test func jsonObjectOffersBothJSONActions() {
        let offered = PasteTransform.available(for: textItem(#"{"a":1}"#))
        #expect(offered == [.plainText, .jsonFormatted, .jsonCompact, .lowercase, .uppercase])
    }

    @Test func concealedItemsOfferOnlyPlainText() {
        // Concealed rows keep `text` nil (ADR-021); even with text present, nothing but
        // Plain text is ever offered.
        #expect(PasteTransform.available(for: textItem(nil, concealed: true)) == [.plainText])
        #expect(
            PasteTransform.available(for: textItem("  {\"A\":1} ", concealed: true)) == [.plainText])
    }

    @Test func imageItemsOfferNothing() {
        let image = ClipboardItem(
            contentHash: "h", kind: .image, imageData: Data([1]), createdAt: now, lastUsedAt: now)
        #expect(PasteTransform.available(for: image).isEmpty)
    }

    @Test func markdownIsOfferedOnlyForItemsWithRichData() {
        #expect(
            PasteTransform.available(for: textItem("Bold", rich: true))
                == [.plainText, .markdown, .lowercase, .uppercase])
        #expect(!PasteTransform.available(for: textItem("Bold")).contains(.markdown))
        var huge = textItem("Bold", rich: true)
        huge.richData = Data(count: PasteTransform.maxRichDataBytes + 1)
        #expect(!PasteTransform.available(for: huge).contains(.markdown))
        #expect(PasteTransform.available(for: textItem(nil, rich: true, concealed: true)) == [.plainText])
    }

    @Test func everyActionHasAUniqueKey() {
        let keys = PasteTransform.allCases.map(\.key)
        #expect(Set(keys).count == keys.count)
    }

    // MARK: Applying

    @Test func textActionsProduceTheExpectedText() {
        #expect(PasteTransform.trimmed.apply(to: " \t a b \n") == "a b")
        #expect(PasteTransform.lowercase.apply(to: "Hello WORLD") == "hello world")
        #expect(PasteTransform.uppercase.apply(to: "Straße") == "STRASSE")
        #expect(PasteTransform.plainText.apply(to: " as is ") == " as is ")
    }

    @Test func actionsThatDontApplyReturnNil() {
        #expect(PasteTransform.trimmed.apply(to: "already trimmed") == nil)
        #expect(PasteTransform.jsonFormatted.apply(to: "not json") == nil)
        #expect(PasteTransform.lowercase.apply(to: "123") == nil)
        #expect(PasteTransform.markdown.apply(to: "anything") == nil)
    }
}

@Suite struct JSONReformatterTests {
    @Test func formatsWithTwoSpaceIndentAndKeepsKeyOrder() {
        let input = #"{"zeta":1,"alpha":[true,null,{"b":"x"}],"mid":{}}"#
        let expected = """
            {
              "zeta": 1,
              "alpha": [
                true,
                null,
                {
                  "b": "x"
                }
              ],
              "mid": {}
            }
            """
        #expect(JSONReformatter.reformat(input, style: .formatted) == expected)
    }

    @Test func compactRemovesAllWhitespaceOutsideStrings() {
        let input = """
            {
              "a b" : [ 1 , 2 ],
              "c" :  "  spaced  "
            }
            """
        #expect(JSONReformatter.reformat(input, style: .compact) == #"{"a b":[1,2],"c":"  spaced  "}"#)
    }

    @Test func numberLiteralsAreKeptExactly() {
        let input = #"[12345678901234567890, 1.10, -0.0, 1e400, 3.141592653589793238]"#
        #expect(
            JSONReformatter.reformat(input, style: .compact)
                == "[12345678901234567890,1.10,-0.0,1e400,3.141592653589793238]")
    }

    @Test func stringsWithEscapesAndStructuralCharactersAreCopiedVerbatim() {
        let input = #"{"q": "say \"hi\", {not: [json]}", "slash": "a\\", "u": "é é 🧊"}"#
        #expect(
            JSONReformatter.reformat(input, style: .compact)
                == #"{"q":"say \"hi\", {not: [json]}","slash":"a\\","u":"é é 🧊"}"#)
    }

    @Test func emptyContainersStayOnOneLine() {
        #expect(JSONReformatter.reformat("{ }", style: .formatted) == "{}")
        #expect(JSONReformatter.reformat("[\n]", style: .formatted) == "[]")
        #expect(JSONReformatter.reformat(#"{"a": [ ]}"#, style: .formatted) == "{\n  \"a\": []\n}")
    }

    @Test func formattingIsStableAndCompactRoundTrips() throws {
        let input = #"{"k":[1,{"n":"v"}],"e":{}}"#
        let formatted = try #require(JSONReformatter.reformat(input, style: .formatted))
        #expect(JSONReformatter.reformat(formatted, style: .formatted) == formatted)
        #expect(JSONReformatter.reformat(formatted, style: .compact) == input)
    }

    @Test func surroundingWhitespaceIsDropped() {
        #expect(JSONReformatter.reformat("\n  [1, 2]  \n", style: .compact) == "[1,2]")
    }

    @Test func invalidInputAndScalarsAreRejected() {
        let invalid = [
            "", "   ", "42", #""text""#, "true", "{", #"{"a":1,}"#, "[1,]", "[1 2]", "{a:1}",
            "[1] x", "[01]", "[1.]", "[.5]", "[+1]", "[1e]", "[tru]", "[NaN]", #"["\x"]"#,
            #"["\u12"]"#, "[\"tab\there\"]", #"{"a" 1}"#, "{1:2}", "[[[]]",
        ]
        for input in invalid {
            #expect(!JSONReformatter.isContainer(input), "\(input)")
            #expect(JSONReformatter.reformat(input, style: .formatted) == nil, "\(input)")
        }
    }

    @Test func validEdgeCasesAreAccepted() {
        for input in [
            "[]", "{}", #"[-0, 0.5e-3, 1E+2, 1e400]"#, #"["\u00e9\n\/"]"#, #"[true,false,null]"#,
            " \n[ { \"a\" : [ ] } ]\t",
        ] {
            #expect(JSONReformatter.isContainer(input), "\(input)")
        }
    }

    @Test func nestingDeeperThanTheLimitIsRejectedWithoutCrashing() {
        let ok = String(repeating: "[", count: JSONReformatter.maxDepth)
            + String(repeating: "]", count: JSONReformatter.maxDepth)
        let tooDeep = String(repeating: "[", count: 100_000) + String(repeating: "]", count: 100_000)
        #expect(JSONReformatter.isContainer(ok))
        #expect(!JSONReformatter.isContainer(tooDeep))
    }

    @Test func textOverTheSizeCapIsRejected() {
        let element = #""0123456789","#
        let big = "[" + String(repeating: element, count: JSONReformatter.maxBytes / element.utf8.count)
            + #""end"]"#
        #expect(big.utf8.count > JSONReformatter.maxBytes)
        #expect(!JSONReformatter.isContainer(big))
        #expect(JSONReformatter.isContainer(#"["0123456789","end"]"#))
    }
}
