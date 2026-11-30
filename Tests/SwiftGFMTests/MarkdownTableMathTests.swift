// SPDX-License-Identifier: Apache-2.0

import Testing

@testable import SwiftGFM

private func tableFormulaOccurrences(_ document: MarkdownDocument) -> [MarkdownMathOccurrence] {
    var values: [MarkdownMathOccurrence] = []
    document.walk { node in
        if let value = node.math { values.append(value) }
        return .visitChildren
    }
    return values
}

@Test func tableMathOptInCapturesTypedInlineLeavesAfterGFMCellDecoding() throws {
    let source =
        "Outside $outer$.\n\n| H | Image |\n| --- | --- |\n| $x^2$ | ![alt](/image) |\n"
        + "| $a\\|b$ | " + String(repeating: "\u{60}", count: 1) + "$code$"
        + String(repeating: "\u{60}", count: 1) + " |\n"
    let engine = MarkdownEngine()
    let ordinary = try engine.parseRecognizingMath(source)
    #expect(ordinary.tableMathPolicy == .excluded)
    #expect(ordinary.containsTablesWithoutMath)
    #expect(tableFormulaOccurrences(ordinary).map(\.literal) == ["outer"])

    let selected = try engine.parseRecognizingMath(source, tableCells: .decodedCellContent)
    #expect(selected.tableMathPolicy == .decodedCellContent)
    #expect(!selected.containsTablesWithoutMath)
    #expect(Array(selected.source.utf8) == Array(source.utf8))
    let values = tableFormulaOccurrences(selected)
    #expect(values.map(\.literal) == ["outer", "x^2", "a|b"])
    #expect(values.map(\.source) == ["$outer$", "$x^2$", "$a|b$"])
    #expect(values.map(\.origin) == [.documentSource, .decodedTableCell, .decodedTableCell])
    #expect(values.map(\.index) == [0, 1, 2])
    #expect(values.allSatisfy { !$0.displayMode })
    let table = try #require(selected.root.children.last)
    guard case .table = table.kind else {
        Issue.record("Expected table")
        return
    }
    let body = try #require(table.children.dropFirst().first)
    let cell = try #require(body.children.first)
    let node = try #require(cell.children.first)
    let formula = try #require(node.math)
    #expect(node.semanticKind == .inlineMath(formula))
    #expect(node.children.isEmpty)
    #expect(formula.origin == .decodedTableCell)
}

@Test func tableMathOptInKeepsHTMLStreamAndASTInAgreementWithoutChangingDefault() throws {
    let source = "| Math | Literal |\n| --- | --- |\n| $a\\|b$ | ![$alt$](/image) |\n| $\\alpha$ | $$display$$ |\n"
    let engine = MarkdownEngine()
    let plain = try engine.render(source)
    let ast = try engine.parseRecognizingMath(source, tableCells: .decodedCellContent)
    let html = try engine.renderRecognizingMath(source, tableCells: .decodedCellContent)
    let values = html.parts.compactMap { part -> MarkdownMathOccurrence? in
        if case .math(let value) = part { return value }
        return nil
    }
    #expect(html.tableMathPolicy == .decodedCellContent)
    #expect(!html.containsTablesWithoutMath)
    #expect(values == tableFormulaOccurrences(ast))
    #expect(values.map(\.literal) == ["a|b", "\\alpha"])
    #expect(values.allSatisfy { $0.origin == .decodedTableCell && !$0.displayMode })
    let reconstructed = html.parts.map { part -> String in
        switch part {
        case .html(let text): return text
        case .math(let value): return value.source
        }
    }.joined()
    #expect(reconstructed.contains("<table>"))
    #expect(reconstructed.contains("<td>$a|b$</td>"))
    #expect(reconstructed.contains("alt=\"$alt$\""))
    #expect(reconstructed.contains("$$display$$"))
    let excluded = try engine.renderRecognizingMath(source, tableCells: .excluded)
    #expect(excluded == (try engine.renderRecognizingMath(source)))
    #expect(excluded.containsTablesWithoutMath)
    #expect(try engine.render(source) == plain)
}
