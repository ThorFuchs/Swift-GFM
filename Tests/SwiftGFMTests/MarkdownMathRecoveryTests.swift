// SPDX-License-Identifier: Apache-2.0

import Testing

@testable import SwiftGFM

private let engine = MarkdownEngine(configuration: MarkdownConfiguration(extensions: .gfm, options: [.sourcePositions]))

private func formulas(_ document: MarkdownDocument) -> [String] {
    var result: [String] = []
    document.walk { node in
        if let math = node.math { result.append(math.source) }
        return .visitChildren
    }
    return result
}

private func text(_ document: MarkdownDocument) -> String {
    var result = ""
    document.walk { node in
        if case .text(let literal) = node.kind { result += literal }
        return .visitChildren
    }
    return result
}

private func opener(_ document: MarkdownDocument, _ index: Int = 0) -> String? {
    document.mathDiagnostics[index].byteRange.flatMap { document.bytes(in: $0) }.map {
        String(decoding: $0, as: UTF8.self)
    }
}

@Test func strictRecoveryKeepsWholeDocumentErrors() throws {
    #expect(throws: MarkdownMathError.unclosedDisplay) {
        try engine.parseRecognizingMath("a $x$\n\n$$\ny\n", recovery: .strict)
    }
    #expect(throws: MarkdownMathError.nulInSource) { try engine.parseRecognizingMath("a\u{0}", recovery: .strict) }
    #expect(throws: MarkdownMathError.unclosedDisplay) { try engine.renderRecognizingMath("$$\ny\n") }
}

@Test func unclosedDisplayDegradesOnlyItsOpener() throws {
    let document = try engine.parseRecognizingMath("a $x$\n\n$$\ny $z$\n\n$$w$$\n", recovery: .perFormula)
    #expect(formulas(document) == ["$x$", "$z$", "$$w$$"])
    #expect(document.mathDiagnostics.map(\.code) == [.unclosedDisplay])
    #expect(opener(document) == "$$")
    #expect(document.mathDiagnostics[0].byteRange == MarkdownByteRange(lowerBound: 7, upperBound: 9))
    #expect(text(document).contains("$$"))
}

@Test func unclosedDisplayInContainerLeavesLaterMathIntact() throws {
    let document = try engine.parseRecognizingMath("> $$\n> a\n\n$$\nb\n$$\n", recovery: .perFormula)
    #expect(formulas(document) == ["$$\nb\n$$"])
    #expect(document.mathDiagnostics.count == 1)
    #expect(document.mathDiagnostics[0].byteRange == MarkdownByteRange(lowerBound: 2, upperBound: 4))
}

@Test func cascadingUnclosedOpenersAreAllReported() throws {
    // Disabling the first opener exposes "> $$" as a new opener inside a quote.
    let document = try engine.parseRecognizingMath("$$\n> $$\n> c\n", recovery: .perFormula)
    #expect(formulas(document).isEmpty)
    #expect(document.mathDiagnostics.map(\.code) == [.unclosedDisplay, .unclosedDisplay])
    #expect(opener(document, 0) == "$$" && opener(document, 1) == "$$")
    #expect(document.mathDiagnostics.map { $0.byteRange?.lowerBound } == [0, 5])
}

@Test func manyCascadesFallBackToNoMultilineDisplay() throws {
    var source = "$$\n"
    for depth in 1...8 { source += String(repeating: "> ", count: depth) + "$$\n" }
    let document = try engine.parseRecognizingMath(source + "$$x$$\n", recovery: .perFormula)
    #expect(formulas(document) == ["$$x$$"])
    #expect(document.mathDiagnostics.allSatisfy { $0.code == .unclosedDisplay || $0.code == .multilineDisplayStopped })
    #expect(document.mathDiagnostics.filter { $0.code == .multilineDisplayStopped }.count == 1)
    #expect(!document.mathDiagnostics.isEmpty)
}

@Test func nulIsReportedAndBlockRangesStayExact() throws {
    let document = try engine.parseRecognizingMath("a\u{0} $x$\n\n$$\ny\n$$\n", recovery: .perFormula)
    #expect(formulas(document).count == 2)
    #expect(document.mathDiagnostics.map(\.code) == [.nulInSource])
    #expect(document.mathDiagnostics[0].byteRange == MarkdownByteRange(lowerBound: 1, upperBound: 2))
}

@Test func renderRecoveryMatchesParseRecovery() throws {
    let source = "a $x$\n\n$$\ny $z$\n"
    let rendered = try engine.renderRecognizingMath(source, recovery: .perFormula)
    let parsed = try engine.parseRecognizingMath(source, recovery: .perFormula)
    let renderedFormulas = rendered.parts.compactMap { part -> String? in
        if case .math(let math) = part { return math.source }
        return nil
    }
    #expect(renderedFormulas == formulas(parsed))
    #expect(rendered.mathDiagnostics == parsed.mathDiagnostics)
}

@Test func cleanDocumentsHaveNoDiagnostics() throws {
    #expect(try engine.parseRecognizingMath("$x$\n\n$$\ny\n$$\n", recovery: .perFormula).mathDiagnostics.isEmpty)
    #expect(try engine.parse("$$\n").mathDiagnostics.isEmpty)
}

@Test func deepCascadesKeepEarlierFormulasAndReportEveryOpener() throws {
    let source = "$$\nok\n$$\n\n$$\n- $$\n  - $$\n    - $$\n      - $$\n        - $$\n          - $$\n"
    let document = try engine.parseRecognizingMath(source, recovery: .perFormula)
    #expect(formulas(document) == ["$$\nok\n$$"])
    // Three passes disable the openers on lines 5-7; the fourth stops
    // multi-line recognition from line 8, which covers lines 9-11 as well.
    #expect(
        document.mathDiagnostics.map(\.code) == [
            .unclosedDisplay, .unclosedDisplay, .unclosedDisplay, .multilineDisplayStopped,
        ])
    #expect(document.mathDiagnostics.map { $0.byteRange?.lowerBound } == [10, 15, 22, 31])
}

@Test func diagnosticsAreInDocumentOrder() throws {
    let document = try engine.parseRecognizingMath("$$\na\n\nb\u{0}\n", recovery: .perFormula)
    #expect(document.mathDiagnostics.map(\.code) == [.unclosedDisplay, .nulInSource])
}
