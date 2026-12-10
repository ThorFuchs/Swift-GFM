// SPDX-License-Identifier: Apache-2.0

import Testing

@testable import SwiftGFM

private let positions = MarkdownConfiguration(extensions: .gfm, options: [.sourcePositions, .footnotes])

/// Every block's byte slice, in preorder, as (kind label, text).
private func blockSlices(_ source: String, _ configuration: MarkdownConfiguration = positions) throws -> [String] {
    let document = try MarkdownEngine(configuration: configuration).parse(source)
    var slices: [String] = []
    document.walk { node in
        if let range = node.byteRange, let bytes = document.bytes(in: range) {
            slices.append(String(decoding: bytes, as: UTF8.self))
        } else if node.kind.isBlock {
            slices.append("<nil>")
        }
        return .visitChildren
    }
    return slices
}

@Test func byteRangesCoverParagraphsAndDropTrailingBlankLines() throws {
    #expect(try blockSlices("Hello\nworld\n\n\nNext\n") == ["Hello\nworld\n\n\nNext\n", "Hello\nworld", "Next"])
}

@Test func byteRangesHandleCRLFAndMultibyteText() throws {
    #expect(try blockSlices("# Head\r\n\r\npara one\r\ntwo\r\n").dropFirst() == ["# Head", "para one\r\ntwo"])
    #expect(try blockSlices("Grüße 🎉\n\n- ä\n- ö\n").dropFirst() == ["Grüße 🎉", "- ä\n- ö", "- ä", "ä", "- ö", "ö"])
    #expect(try blockSlices("a\rb\r\rc").dropFirst() == ["a\rb", "c"])
}

@Test func byteRangesTrimLooseListEnvelopes() throws {
    #expect(
        try blockSlices("- a\n\n- b\n\n\n- c\n\nafter\n").dropFirst()
            == ["- a\n\n- b\n\n\n- c", "- a", "a", "- b", "b", "- c", "c", "after"])
    #expect(
        try blockSlices("1. item\n\n   - sub\n     more\n\n2. two\n").dropFirst(2).first
            == "1. item\n\n   - sub\n     more")
}

@Test func byteRangesCoverCodeHTMLAndTables() throws {
    #expect(try blockSlices("```swift\nlet x = 1\n").dropFirst() == ["```swift\nlet x = 1"])
    #expect(try blockSlices("```\ncode\n```\n\n\ntext").dropFirst() == ["```\ncode\n```", "text"])
    #expect(try blockSlices("    code\n\n    more\n\n\npara").dropFirst() == ["    code\n\n    more", "para"])
    #expect(try blockSlices("<div>\nhi\n</div>\n\npara").dropFirst() == ["<div>\nhi\n</div>", "para"])
    #expect(
        try blockSlices("| a | b |\n|---|---|\n| 1 | 2 |\n\nx").dropFirst()
            == [
                "| a | b |\n|---|---|\n| 1 | 2 |", "| a | b |", " a ", " b ", "| 1 | 2 |", " 1 ", " 2 ", "x",
            ])
}

@Test func byteRangesHandleQuotesSetextBOMAndFootnotes() throws {
    #expect(try blockSlices("> a\n> b\n\n> c\nlazy\n").dropFirst() == ["> a\n> b", "a\n> b", "> c\nlazy", "c\nlazy"])
    #expect(try blockSlices("Title\n=====\n\ntext\n").dropFirst() == ["Title\n=====", "text"])
    #expect(try blockSlices("\u{FEFF}# Title\n\ntext\n").dropFirst() == ["# Title", "text"])
    #expect(
        try blockSlices("Text[^1]\n\n[^1]: Note\n    cont\n").dropFirst()
            == ["Text[^1]", "[^1]: Note\n    cont", "Note\n    cont"])
}

@Test func byteRangesCorrectForNulReplacement() throws {
    #expect(try blockSlices("a\u{0}b\n\n# x\u{0}y\n").dropFirst() == ["a\u{0}b", "# x\u{0}y"])
}

@Test func documentRangeCoversWholeSourceAndInlinesHaveNone() throws {
    let source = "*a* `b`\n"
    let document = try MarkdownEngine(configuration: positions).parse(source)
    #expect(document.root.byteRange == MarkdownByteRange(lowerBound: 0, upperBound: source.utf8.count))
    var inlineRanges = 0
    document.walk { node in
        if !node.kind.isBlock, node.byteRange != nil { inlineRanges += 1 }
        return .visitChildren
    }
    #expect(inlineRanges == 0)
}

@Test func byteRangesRequireSourcePositions() throws {
    let document = try MarkdownEngine(configuration: .gfm).parse("# a\n")
    #expect(document.root.byteRange == nil)
    #expect(document.root.children[0].byteRange == nil)
}

@Test func lineIndexConvertsBetweenLinesAndBytes() {
    let index = MarkdownLineIndex("ab\r\ncd\ref\n")
    #expect(index.lineCount == 4)
    #expect(index.lineStart(2) == 4)
    #expect(index.lineContentEnd(2) == 6)
    #expect(index.lineEnd(1) == 4)
    #expect(index.lineStart(4) == 10)
    #expect(index.line(containing: 5) == 2)
    #expect(index.line(containing: 10) == 4)
    #expect(index.byteOffset(line: 3, column: 2) == 8)
    #expect(index.lineStart(5) == nil)
}

/// Every block range must lie within its parent's range and not overlap a sibling.
/// cmark moves footnote definitions to the end of the document, so siblings are
/// compared in source order rather than child order.
@Test func blockRangesNestAndDoNotOverlap() throws {
    let source = """
        # Title

        Para with *emphasis* and `code`.

        - one
        - two

          continued

        > quote
        > > nested

        | h | i |
        |---|---|
        | 1 | 2 |

        ```
        fenced
        ```

        [^n]: footnote

        Text[^n]
        """
    let document = try MarkdownEngine(configuration: positions).parse(source)
    func check(_ node: MarkdownNode) {
        guard let parent = node.byteRange else { return }
        var previousEnd = parent.lowerBound
        let ordered = node.children.filter { $0.kind.isBlock && $0.byteRange != nil }
            .sorted { $0.byteRange!.lowerBound < $1.byteRange!.lowerBound }
        for child in ordered {
            let range = child.byteRange!
            #expect(range.lowerBound >= previousEnd, "\(child.kind) overlaps a sibling")
            #expect(range.upperBound <= parent.upperBound, "\(child.kind) escapes \(node.kind)")
            previousEnd = range.upperBound
            check(child)
        }
    }
    check(document.root)
}

/// Every formula's byte slice (or nil) in document order.
private func mathSlices(_ source: String, tableCells: MarkdownTableMathPolicy = .excluded) throws -> [String?] {
    let document = try MarkdownEngine(configuration: positions).parseRecognizingMath(source, tableCells: tableCells)
    var slices: [String?] = []
    document.walk { node in
        if node.math != nil {
            slices.append(node.byteRange.flatMap { document.bytes(in: $0) }.map { String(decoding: $0, as: UTF8.self) })
        }
        return .visitChildren
    }
    return slices
}

@Test func displayMathRangeIncludesClosingFence() throws {
    #expect(try mathSlices("a\n\n$$\nx^2\n$$\n\nb\n") == ["$$\nx^2\n$$"])
    #expect(try mathSlices("> $$\n> y\n> $$\n") == ["$$\n> y\n> $$"])
    #expect(try mathSlices("$$x$$\n\nb") == ["$$x$$"])
}

@Test func inlineMathRangesFollowContainersAndSkipCodeSpans() throws {
    #expect(
        try mathSlices("Text $a+b$ and `$c$` then $d$.\n> quote $q$\n- item $i$\n# Head $h$ #\n")
            == ["$a+b$", "$d$", "$q$", "$i$", "$h$"])
    #expect(try mathSlices("line one  \n  line $two$\n") == ["$two$"])
    #expect(try mathSlices("Grüße $ä$\r\n> 🎉 $\\beta$\r\n") == ["$ä$", "$\\beta$"])
    #expect(try mathSlices("- a\n\n  > b $x$ c $x$\n") == ["$x$", "$x$"])
}

@Test func tableCellMathHasNoByteRange() throws {
    // Cell spelling is decoded by the table extension, so no source bytes are promised.
    #expect(try mathSlices("| a |\n| - |\n| $x$ |\n", tableCells: .decodedCellContent) == [nil])
}

@Test func inlineMathIsAnchoredAfterReferenceDefinitions() throws {
    // The definition's title also spells `$x$`; the formula is on line 2.
    let source = "[a]: /u \"$x$\"\n$x$ b\n"
    let document = try MarkdownEngine(configuration: positions).parseRecognizingMath(source)
    var ranges: [MarkdownByteRange?] = []
    document.walk { node in
        if node.math != nil { ranges.append(node.byteRange) }
        return .visitChildren
    }
    #expect(ranges == [MarkdownByteRange(lowerBound: 14, upperBound: 17)])
    #expect(try mathSlices("[a]: /u\nfoo $x$ bar\n") == ["$x$"])
}

@Test func inlineMathRangesSurviveTrimmedLinesAndRepeats() throws {
    #expect(try mathSlices("x\n$a$ $a$ \n") == ["$a$", "$a$"])
    #expect(try mathSlices("# $a$ $a$ #\n") == ["$a$", "$a$"])
    #expect(try mathSlices("x\n`$a$` $a$ \n") == ["$a$"])
    #expect(try mathSlices("Title $t$ $t$\n===\n") == ["$t$", "$t$"])
    #expect(try mathSlices("> a\nlazy $l$\n") == ["$l$"])
}

@Test func containerRangesEndWithTheirLastChild() throws {
    #expect(try blockSlices("> - a\n>\n").dropFirst() == ["> - a", "- a", "- a", "a"])
    #expect(try blockSlices("> - a\n>\n>\n> - b\n").dropFirst(3).first == "- a")
    #expect(try blockSlices(">     code\n>\n>     more\n>\n").dropFirst(2).first == "    code\n>\n>     more")
}

@Test func indentedCodeStartsFourColumnsBeforeItsContent() throws {
    #expect(try blockSlices("- a\n\n      code\n").last == "    code")
    #expect(try blockSlices(">     code\n").last == "    code")
    #expect(try blockSlices("\tcode\n").last == "\tcode")
    #expect(try blockSlices("    a\n\n\n    b\n\n\nnext\n").dropFirst().first == "    a\n\n\n    b")
}

@Test func emptyDocumentHasAnEmptyRange() throws {
    let document = try MarkdownEngine(configuration: positions).parse("")
    #expect(document.root.byteRange == MarkdownByteRange(lowerBound: 0, upperBound: 0))
}

@Test func nulOffsetsAreIndexedOnce() throws {
    let index = MarkdownLineIndex("a\u{0}b\n\u{0}\u{0}c")
    // cmark sees "a\u{FFFD}b": column 5 is "b".
    #expect(index.byteOffset(line: 1, column: 5) == 2)
    #expect(index.byteOffset(line: 2, column: 7) == 6)
    #expect(index.byteOffset(line: 2, column: 1) == 4)
    #expect(try blockSlices("a\u{0}b\n\nc\u{0}\n").dropFirst() == ["a\u{0}b", "c\u{0}"])
}
