// SPDX-License-Identifier: Apache-2.0

/// One named, comparable set of parse settings.
///
/// Every layer that parses the same document for the same purpose should use
/// the same profile, so their trees agree, and can use ``identity`` as part of
/// a cache key. Render-only settings (`tagFilter`, `allowUnsafeHTML`, line-break
/// rendering) belong to the renderer, not to the parse profile.
public struct MarkdownParseProfile: Sendable, Hashable {
    /// Extensions and options handed to cmark.
    public var configuration: MarkdownConfiguration
    /// Recognize `$` and `$$` mathematics as typed formula nodes.
    public var recognizesMath: Bool
    /// Cell-math policy when ``recognizesMath`` is true.
    public var tableCells: MarkdownTableMathPolicy
    /// Recovery policy when ``recognizesMath`` is true.
    public var mathRecovery: MarkdownMathRecovery

    /// Creates a profile. Math is off unless requested.
    public init(
        configuration: MarkdownConfiguration, recognizesMath: Bool = false,
        tableCells: MarkdownTableMathPolicy = .excluded, mathRecovery: MarkdownMathRecovery = .strict
    ) {
        self.configuration = configuration
        self.recognizesMath = recognizesMath
        self.tableCells = tableCells
        self.mathRecovery = mathRecovery
    }

    /// The ViewMarkdown 1.0 parse: GFM tables, strikethrough, autolinks and
    /// task lists; footnotes; source positions with byte ranges; `$` math
    /// including decoded table cells, with per-formula recovery. GitHub alerts
    /// are recognized in every parse.
    public static let viewMarkdownV1 = Self(
        configuration: MarkdownConfiguration(
            extensions: [.table, .strikethrough, .autolink, .taskList], options: [.sourcePositions, .footnotes]),
        recognizesMath: true, tableCells: .decodedCellContent, mathRecovery: .perFormula)

    /// Bumped whenever the AST this package produces for the same input and
    /// settings changes, for example new byte-range rules.
    static let astRevision = 2

    /// A stable string naming everything that determines the parsed tree:
    /// the AST revision, the pinned cmark revision, extension and option bits
    /// and the math settings. Width and resource limits are not included;
    /// limits only decide whether a parse succeeds.
    public var identity: String {
        let cells = tableCells == .decodedCellContent ? "cells" : "nocells"
        let math = recognizesMath ? "math-\(cells)-\(mathRecovery.tolerant ? "recover" : "strict")" : "nomath"
        return "swiftgfm-ast\(Self.astRevision)-cmark\(MarkdownEngine.backendRevision.prefix(12))"
            + "-x\(configuration.extensions.rawValue)-o\(configuration.options.rawValue)-\(math)"
    }

    /// Parses `source` with this profile.
    public func parse(_ source: String) throws -> MarkdownDocument {
        let engine = MarkdownEngine(configuration: configuration)
        guard recognizesMath else { return try engine.parse(source) }
        return try engine.parseRecognizingMath(source, tableCells: tableCells, recovery: mathRecovery)
    }
}
