// SPDX-License-Identifier: Apache-2.0

/// Explicit math recognition policy for GFM table cells.
/// The existing math APIs use excluded unless a caller opts in.
public enum MarkdownTableMathPolicy: Sendable, Hashable {
    /// Preserve the existing exclusion of table-cell math.
    case excluded
    /// Recognize inline math in the backend's decoded cell content.
    /// GFM table delimiter and escaped-pipe processing takes precedence.
    case decodedCellContent
}

/// The spelling authority for one formula's captured strings.
public enum MarkdownMathOrigin: Sendable, Hashable {
    /// Captured document spelling, excluding Markdown container prefixes.
    case documentSource
    /// Captured after GFM table-cell splitting and escaped-pipe decoding.
    /// Not a byte-exact range or substring of the document source.
    case decodedTableCell
}

/// A formula captured before Markdown inline interpretation.
public struct MarkdownMathOccurrence: Sendable, Hashable {
    /// Zero-based occurrence order in the resulting document stream.
    public let index: Int
    /// TeX between delimiters, with the spelling authority given by origin.
    public let literal: String
    /// Delimited captured spelling suitable for an escaped fallback.
    public let source: String
    /// Whether the formula is a display block rather than inline content.
    public let displayMode: Bool
    /// Distinguishes original document spelling from decoded cell spelling.
    public let origin: MarkdownMathOrigin

    init(
        index: Int, literal: String, source: String, displayMode: Bool,
        origin: MarkdownMathOrigin = .documentSource
    ) {
        self.index = index
        self.literal = literal
        self.source = source
        self.displayMode = displayMode
        self.origin = origin
    }
}

/// One piece of an HTML document stream with math positions kept separate.
public enum MarkdownMathPart: Sendable, Hashable {
    /// An HTML fragment; neighboring pieces need not be complete HTML documents.
    case html(String)
    /// A formula to render separately at this position.
    case math(MarkdownMathOccurrence)
}

/// The result of an opt-in math-aware HTML parse.
public struct MarkdownMathDocument: Sendable, Hashable {
    /// Pieces in document order. Render formulas after the parser call returns.
    public let parts: [MarkdownMathPart]
    /// A table was present while cell math was excluded; not evidence of formulas in cells.
    public let containsTablesWithoutMath: Bool
    /// Exact selected cell-math policy.
    public let tableMathPolicy: MarkdownTableMathPolicy
    /// Formulas degraded to text under ``MarkdownMathRecovery/perFormula``.
    public let mathDiagnostics: [MarkdownMathDiagnostic]

    init(
        parts: [MarkdownMathPart], containsTablesWithoutMath: Bool,
        tableMathPolicy: MarkdownTableMathPolicy = .excluded, mathDiagnostics: [MarkdownMathDiagnostic] = []
    ) {
        self.mathDiagnostics = mathDiagnostics
        self.parts = parts
        self.containsTablesWithoutMath = containsTablesWithoutMath
        self.tableMathPolicy = tableMathPolicy
    }
}

/// Failures specific to the opt-in math parser.
public enum MarkdownMathError: Error, Sendable, Equatable {
    /// Unsafe raw HTML is incompatible with guaranteed HTML-text insertion positions.
    case unsafeHTML
    /// NUL is normalized by cmark before callbacks, so original bytes cannot be promised.
    /// Thrown only under ``MarkdownMathRecovery/strict``.
    case nulInSource
    /// An opening display fence had no closing fence in its Markdown container.
    /// Thrown only under ``MarkdownMathRecovery/strict``.
    case unclosedDisplay
    /// The math parser could not safely complete or exceeded its scanning budget.
    case parserUnavailable
    /// The rendered output could not be divided safely at every math position.
    case invalidDocumentStream
}
