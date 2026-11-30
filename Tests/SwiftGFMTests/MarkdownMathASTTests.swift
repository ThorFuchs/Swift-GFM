// SPDX-License-Identifier: Apache-2.0

import Testing

@testable import SwiftGFM

private func astMath(_ document: MarkdownDocument) -> [MarkdownMathOccurrence] {
    var result: [MarkdownMathOccurrence] = []
    document.walk { node in
        if let math = node.math { result.append(math) }
        return .visitChildren
    }
    return result
}

private func htmlMath(_ engine: MarkdownEngine, _ source: String) throws -> [MarkdownMathOccurrence] {
    try engine.renderRecognizingMath(source).parts.compactMap {
        if case .math(let value) = $0 { return value }
        return nil
    }
}

@Test func mathASTCapturesTypedLeavesWithoutMarkers() throws {
    let source = "# Before **$a*b + \\alpha\\_x$** after\n\n$$\r\nx \\| y\r\n$$\r\n"
    let engine = MarkdownEngine(configuration: .init(options: [.sourcePositions]))
    let document = try engine.parseRecognizingMath(source)
    #expect(document.mathRecognitionEnabled)
    #expect(!document.containsTablesWithoutMath)
    #expect(Array(document.source.utf8) == Array(source.utf8))
    #expect(document.configuration == engine.configuration)
    let heading = try #require(document.root.children.first)
    #expect(heading.semanticKind == .markdown(.heading(level: 1)))
    let strong = try #require(heading.children.first { $0.kind == .strong })
    let inline = try #require(strong.children.first)
    let first = try #require(inline.math)
    #expect(first.index == 0)
    #expect(first.literal == "a*b + \\alpha\\_x")
    #expect(first.source == "$a*b + \\alpha\\_x$")
    #expect(inline.semanticKind == .inlineMath(first))
    #expect(inline.kind == .customInline(onEnter: first.source, onExit: ""))
    #expect(inline.children.isEmpty)
    let display = try #require(document.root.children.last)
    let second = try #require(display.math)
    #expect(second.index == 1)
    #expect(Array(second.literal.utf8) == Array("x \\| y\r\n".utf8))
    #expect(Array(second.source.utf8) == Array("$$\r\nx \\| y\r\n$$".utf8))
    #expect(display.semanticKind == .displayMath(second))
    #expect(display.kind == .customBlock(onEnter: second.source, onExit: ""))
    #expect(display.children.isEmpty)
    let expected = try htmlMath(engine, source)
    #expect(astMath(document) == expected)
}

@Test func mathASTMatchesExistingRecognitionCorpus() throws {
    let engine = MarkdownEngine()
    let sources = [
        "plain text\n",
        "A \\$literal\\$ and `$code$`.\n",
        "`$code$` ![$alt$](img.png) and $yes$\n",
        "[$a&amp;b$](https://example.com) costs $12 and $34, then $x$.\n",
        "> $$\n> x * y\n> $$\n\n- $$z^2$$\n\n| H |\n| --- |\n| $a\\|b$ |\n",
        "Größe $α+β$",
        "$$\\frac{1}{2}$$",
        "$$\rα+β\r$$",
        #"\$escaped\$ \\$x$ $a\$b$ $3.50 and $7.00; $ok$."#,
        "a $x$\u{301}, ❤️$y$; Preis $5 und $10; \\$z\\$; `$q$`.",
        #"<span title="$attr$">$content$</span> <!-- $comment$ --> [link](/url "$title$")"#,
        "SWIFTGFMMATHauthorZ0END $x$ SWIFTGFMMATHauthorZ1END",
        "$ a$", "$a $", "$a$$", "$$a$", "unmatched $x", "\\$$x\\$$",
        "a\u{301}$x$\u{301}\n",
        "$é$ $e\u{301}$ $x$ $x$",
    ]
    for source in sources {
        let ast = try engine.parseRecognizingMath(source)
        let html = try engine.renderRecognizingMath(source)
        let expected = html.parts.compactMap { part -> MarkdownMathOccurrence? in
            if case .math(let math) = part { return math }
            return nil
        }
        let actual = astMath(ast)
        #expect(actual == expected, "\(source)")
        #expect(actual.map { Array($0.literal.utf8) } == expected.map { Array($0.literal.utf8) })
        #expect(actual.map { Array($0.source.utf8) } == expected.map { Array($0.source.utf8) })
        #expect(ast.containsTablesWithoutMath == html.containsTablesWithoutMath)
        #expect(Array(ast.source.utf8) == Array(source.utf8))
    }
}

@Test func ordinaryASTRemainsOptInAndRetainsOldKindCatalogue() throws {
    let engine = MarkdownEngine()
    let source = "# A $x$ example\n\n$$y$$"
    let plain = try engine.parse(source)
    let math = try engine.parseRecognizingMath(source)
    #expect(!plain.mathRecognitionEnabled)
    #expect(!plain.containsTablesWithoutMath)
    #expect(astMath(plain).isEmpty)
    #expect(astMath(math).count == 2)
    plain.walk { node in
        #expect(node.semanticKind == .markdown(node.kind))
        return .visitChildren
    }
    let ordinary = "# Hello **world**\n\n- one\n- two\n"
    let a = try engine.parse(ordinary)
    let b = try engine.parseRecognizingMath(ordinary)
    #expect(a.root == b.root)
    #expect(a != b)  // Distinct explicitly selected parse profiles.
    #expect(try engine.render(source) == "<h1>A $x$ example</h1>\n<p>$$y$$</p>\n")
}

@Test func mathASTPreservesContainerAndReferenceHierarchy() throws {
    let source =
        "> [**$x$**][ref]\n>\n> $$\n> y\n> $$\n\n- $$z$$\n\n| H |\n| --- |\n| $no$ |\n\n"
        + "[ref]: /manual \"title\"\n"
    let engine = MarkdownEngine()
    let doc = try engine.parseRecognizingMath(source)
    let expected = try htmlMath(engine, source)
    #expect(astMath(doc) == expected)
    #expect(doc.containsTablesWithoutMath)
    #expect(astMath(doc).map(\.literal) == ["x", "y\n", "z"])
    let quote = try #require(doc.root.children.first)
    #expect(quote.kind == .blockQuote)
    let paragraph = try #require(quote.children.first)
    let link = try #require(paragraph.children.first)
    #expect(link.kind == .link(destination: "/manual", title: "title"))
    let strong = try #require(link.children.first)
    #expect(strong.kind == .strong)
    #expect(strong.children.first?.math?.literal == "x")
    #expect(quote.children.last?.math?.displayMode == true)
    #expect(
        doc.root.children.contains {
            if case .list = $0.kind { return true }
            return false
        })
}

@Test func mathASTSharesMathErrorsAndEnforcesASTLimits() throws {
    let engine = MarkdownEngine()
    #expect(throws: MarkdownMathError.unclosedDisplay) { try engine.parseRecognizingMath("$$\nx\n") }
    #expect(throws: MarkdownMathError.nulInSource) { try engine.parseRecognizingMath("$x\0$") }
    let unsafe = MarkdownEngine(configuration: .init(options: [.allowUnsafeHTML]))
    #expect(throws: MarkdownMathError.unsafeHTML) { try unsafe.parseRecognizingMath("$x$") }
    let bytes = MarkdownEngine(configuration: .init(limits: .init(maximumInputUTF8Bytes: 2)))
    #expect(throws: MarkdownEngineError.resourceLimitExceeded(.inputUTF8Bytes, limit: 2, actual: 3)) {
        try bytes.parseRecognizingMath("$x$")
    }
    let nodes = MarkdownEngine(configuration: .init(limits: .init(maximumASTNodes: 2)))
    #expect(throws: MarkdownEngineError.resourceLimitExceeded(.astNodes, limit: 2, actual: 3)) {
        try nodes.parseRecognizingMath("$x$")
    }
    let depth = MarkdownEngine(configuration: .init(limits: .init(maximumASTDepth: 2)))
    #expect(throws: MarkdownEngineError.resourceLimitExceeded(.astDepth, limit: 2, actual: 3)) {
        try depth.parseRecognizingMath("$x$")
    }
    #expect(try engine.parse("Before $x$.\n\n$$\nunclosed\n\n# Later").root.children.count > 1)
}

@Test func mathASTRetainedNodeIsIndependentOfParserAndContext() throws {
    func extract() throws -> MarkdownNode {
        let doc = try MarkdownEngine().parseRecognizingMath("$\\frac{1}{2}$")
        let paragraph = try #require(doc.root.children.first)
        return try #require(paragraph.children.first)
    }
    let retained = try extract()
    let other = try MarkdownEngine().parseRecognizingMath("$different$")
    #expect(astMath(other).first?.literal == "different")
    #expect(retained.math?.literal == "\\frac{1}{2}")
    let repeated = try extract()
    #expect(retained == repeated)
    #expect(Set([retained, repeated]).count == 1)
}

@Test func mathASTManyOccurrencesAndFootnoteOrder() throws {
    let source = (0..<2500).map { "$x_\($0)$" }.joined(separator: " ")
    let document = try MarkdownEngine().parseRecognizingMath(source)
    let occurrences = astMath(document)
    #expect(occurrences.count == 2500)
    #expect(
        occurrences.enumerated().allSatisfy { index, item in
            item.index == index && item.literal == "x_\(index)"
        })
    let engine = MarkdownEngine(configuration: .init(options: [.footnotes]))
    for input in [
        "First[^note] and $x$.\n\n[^note]: A note with $y$.\n",
        "[^note]: A note with $y$.\n\nFirst[^note] and $x$.\n",
    ] {
        let actual = astMath(try engine.parseRecognizingMath(input))
        #expect(actual.map(\.literal) == ["x", "y"])
        let expected = try htmlMath(engine, input)
        #expect(actual == expected)
    }
}

@Test func mathASTConcurrentWithHTMLAndPlainParsing() async throws {
    try await withThrowingTaskGroup(of: Void.self) { group in
        for index in 0..<32 {
            group.addTask {
                let engine = MarkdownEngine()
                let source = "A $x_\(index)$"
                let doc = try engine.parseRecognizingMath(source)
                #expect(astMath(doc).map(\.literal) == ["x_\(index)"])
                let expected = try htmlMath(engine, source)
                #expect(astMath(doc) == expected)
                #expect(astMath(try engine.parse(source)).isEmpty)
            }
        }
        try await group.waitForAll()
    }
}
