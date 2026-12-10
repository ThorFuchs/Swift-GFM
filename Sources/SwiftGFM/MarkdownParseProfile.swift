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
    ///
    /// This preset is frozen: its settings never change. A different
    /// combination would be published under a new name.
    public static let viewMarkdownV1 = Self(
        configuration: MarkdownConfiguration(
            extensions: [.table, .strikethrough, .autolink, .taskList], options: [.sourcePositions, .footnotes]),
        recognizesMath: true, tableCells: .decodedCellContent, mathRecovery: .perFormula)

    /// Bumped whenever the AST this package produces for the same input and
    /// settings changes, for example new byte-range rules.
    static let astRevision = 1

    /// Options that change the parsed tree; the others only affect rendering.
    static let treeOptions: MarkdownOptions = [
        .sourcePositions, .validateUTF8, .smartPunctuation, .liberalHTMLTags, .footnotes, .doubleTildeStrikethrough,
    ]

    /// A stable string naming everything that determines the parsed tree:
    /// the AST revision, the pinned cmark revision, the extensions and options
    /// that affect parsing, and the math settings. Render-only settings (the
    /// tag filter, `allowUnsafeHTML`, line-break and code-block rendering),
    /// width and resource limits are not included; limits only decide whether
    /// a parse succeeds.
    public var identity: String {
        let extensions = configuration.extensions.subtracting(.tagFilter).rawValue
        let options = configuration.options.intersection(Self.treeOptions).rawValue
        let cells = tableCells == .decodedCellContent ? "cells" : "nocells"
        let math = recognizesMath ? "math-\(cells)-\(mathRecovery.tolerant ? "recover" : "strict")" : "nomath"
        return "swiftgfm-ast\(Self.astRevision)-cmark\(MarkdownEngine.backendRevision.prefix(12))"
            + "-x\(extensions)-o\(options)-\(math)"
    }

    /// Parses `source` with this profile.
    public func parse(_ source: String) throws -> MarkdownDocument {
        let engine = MarkdownEngine(configuration: configuration)
        guard recognizesMath else { return try engine.parse(source) }
        return try engine.parseRecognizingMath(source, tableCells: tableCells, recovery: mathRecovery)
    }
}
