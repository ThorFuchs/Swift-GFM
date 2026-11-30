// SPDX-License-Identifier: Apache-2.0

extension MarkdownEngine {
    /// Opt in to a table-cell recognition policy for the typed math AST.
    /// RED scaffold: currently delegates to the existing excluded profile.
    public func parseRecognizingMath(_ source: String, tableCells: MarkdownTableMathPolicy) throws -> MarkdownDocument {
        try parseRecognizingMath(source)
    }

    /// Opt in to the same table-cell policy for the HTML/math stream.
    /// RED scaffold: currently delegates to the existing excluded profile.
    public func renderRecognizingMath(_ source: String, tableCells: MarkdownTableMathPolicy) throws -> MarkdownMathDocument {
        try renderRecognizingMath(source)
    }
}
