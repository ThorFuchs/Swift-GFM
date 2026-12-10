// SPDX-License-Identifier: Apache-2.0

/// How the math parsers handle a problem that concerns individual formulas.
///
/// ``strict`` is the behaviour of the math APIs without a `recovery:`
/// argument: the whole call throws a ``MarkdownMathError``. ``perFormula`` keeps the rest of the document: the
/// affected formulas stay ordinary Markdown text and each degradation is
/// reported in `mathDiagnostics`. Configuration errors, such as
/// ``MarkdownMathError/unsafeHTML``, and resource limits still throw.
public struct MarkdownMathRecovery: Sendable, Hashable {
    let tolerant: Bool

    /// Throw for the whole document, as the overloads without `recovery:` do.
    public static let strict = Self(tolerant: false)
    /// Degrade only the affected formulas and report them as diagnostics.
    public static let perFormula = Self(tolerant: true)
}

/// One formula, or group of formulas, that recovery left as ordinary text.
public struct MarkdownMathDiagnostic: Sendable, Hashable {
    /// What was degraded. Codes are stable strings; new codes may be added.
    public struct Code: RawRepresentable, Sendable, Hashable {
        /// The stable identifier of the code.
        public let rawValue: String
        /// Creates a code from its stable identifier.
        public init(rawValue: String) { self.rawValue = rawValue }

        /// A `$$` opener without a closing fence in its container. The opener
        /// and the lines after it are parsed as ordinary Markdown.
        public static let unclosedDisplay = Self(rawValue: "unclosed-display")
        /// Unclosed openers kept exposing further unclosed openers, so from this
        /// opener on, multi-line `$$` blocks are not recognized in this parse.
        /// Earlier formulas and single-line `$$x$$` formulas are unaffected.
        public static let multilineDisplayStopped = Self(rawValue: "multiline-display-stopped")
        /// The source contains NUL, which cmark replaces with U+FFFD; formulas
        /// containing it have no verified byte range.
        public static let nulInSource = Self(rawValue: "nul-in-source")
    }

    /// What was degraded.
    public let code: Code
    /// The source bytes concerned: the unclosed `$$` opener or the first NUL.
    /// Nil when the diagnostic is not tied to one place.
    public let byteRange: MarkdownByteRange?

    init(_ code: Code, byteRange: MarkdownByteRange? = nil) {
        self.code = code
        self.byteRange = byteRange
    }
}

extension MarkdownEngine {
    /// Parses typed math into the AST with the given recovery policy.
    ///
    /// With ``MarkdownMathRecovery/perFormula`` a half-typed `$$` or a NUL
    /// byte no longer fails the whole parse; see ``MarkdownDocument/mathDiagnostics``.
    ///
    /// - Parameters:
    ///   - source: Markdown input retained in the returned document.
    ///   - tableCells: Whether inline math is recognized in table cells.
    ///   - recovery: How problems confined to formulas are handled.
    /// - Returns: The document with typed formula nodes and any diagnostics.
    /// - Throws: ``MarkdownEngineError`` for configuration and limit failures;
    ///   ``MarkdownMathError`` for unsafe HTML, and under
    ///   ``MarkdownMathRecovery/strict`` for unclosed display math and NUL.
    public func parseRecognizingMath(
        _ source: String, tableCells: MarkdownTableMathPolicy = .excluded, recovery: MarkdownMathRecovery
    ) throws -> MarkdownDocument {
        try parseMath(source, tableCells: tableCells, recovery: recovery)
    }

    /// Produces the HTML/math stream with the given recovery policy.
    ///
    /// - Parameters:
    ///   - source: Markdown input.
    ///   - tableCells: Whether inline math is recognized in table cells.
    ///   - recovery: How problems confined to formulas are handled.
    /// - Returns: HTML pieces and formulas in document order, with any diagnostics.
    /// - Throws: ``MarkdownEngineError`` for configuration and limit failures;
    ///   ``MarkdownMathError`` for unsafe HTML, and under
    ///   ``MarkdownMathRecovery/strict`` for unclosed display math and NUL.
    public func renderRecognizingMath(
        _ source: String, tableCells: MarkdownTableMathPolicy = .excluded, recovery: MarkdownMathRecovery
    ) throws -> MarkdownMathDocument {
        try renderMath(source, tableCells: tableCells, recovery: recovery)
    }
}
