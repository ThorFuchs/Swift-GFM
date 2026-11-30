// SPDX-License-Identifier: Apache-2.0

extension MarkdownEngine {
    /// Opt in to a table-cell recognition policy for the typed math AST.
    /// Decoded cell spelling is explicitly distinguished from source spelling.
    public func parseRecognizingMath(
        _ source: String, tableCells: MarkdownTableMathPolicy
    ) throws -> MarkdownDocument {
        try parseMath(source, tableCells: tableCells)
    }

    /// Opt in to the same table-cell policy for the HTML/math stream.
    /// Raw HTML remains disabled; renderers receive the actual captured TeX.
    public func renderRecognizingMath(
        _ source: String, tableCells: MarkdownTableMathPolicy
    ) throws -> MarkdownMathDocument {
        try renderMath(source, tableCells: tableCells)
    }
}
