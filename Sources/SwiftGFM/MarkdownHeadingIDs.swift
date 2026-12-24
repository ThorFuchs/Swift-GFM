// SPDX-License-Identifier: Apache-2.0

/// A rule that turns heading content into an HTML `id`.
///
/// Swift-GFM's HTML output, like cmark-gfm's, has no heading IDs. Sites add
/// them so that links such as `page.html#installation` work. Two widely used
/// rules are available; they expect different input and give different IDs
/// for the same heading:
///
/// | Heading | ``commonMarkGhPages`` | ``github`` |
/// |---|---|---|
/// | `1. Intro & more` | `intro-amp-more` | `1-intro--more` |
/// | `Ünïcödé Straße!` | `ncd-strae` | `ünïcödé-straße` |
/// | `日本語` | `section` | `日本語` |
///
/// Use a ``MarkdownHeadingIDGenerator`` to apply a style to the headings of
/// one document, so that repeated IDs get a numeric suffix.
public struct MarkdownHeadingIDStyle: RawRepresentable, Sendable, Hashable {
    /// A stable lowercase name, such as `github`.
    public let rawValue: String
    /// Creates a style from its name. Unknown names produce
    /// ``MarkdownHeadingIDGenerator/id(for:)`` results of the ``github`` rule.
    public init(rawValue: String) { self.rawValue = rawValue }

    /// The rule of Jekyll's `CommonMarkGhPages` Markdown converter
    /// (jekyll-commonmark-ghpages 0.5.1), which follows kramdown's
    /// auto-ID style.
    ///
    /// Input is the heading's **rendered inner HTML**, as the converter
    /// passes it: `## Fish &amp; <em>chips</em>` gives `fish-amp-emchipsem`.
    ///
    /// 1. Remove every run of characters other than ASCII letters at the
    ///    start of the content and at the start of each line.
    /// 2. Remove every character other than ASCII letters, digits, spaces
    ///    and hyphens.
    /// 3. Replace each space with a hyphen and lowercase ASCII letters.
    /// 4. Use `section` when the result is empty.
    public static let commonMarkGhPages = Self(rawValue: "commonmark-ghpages")

    /// The rule of github.com's heading anchors, as reproduced by
    /// github-slugger 2.0.0.
    ///
    /// Input is the heading's **plain text**, without markup.
    ///
    /// 1. Lowercase with Unicode case mapping.
    /// 2. Remove every character that is not a letter, a combining mark, a
    ///    decimal digit, connector punctuation (such as `_`), a hyphen or a
    ///    space.
    /// 3. Replace each space with a hyphen.
    ///
    /// The result can be empty, for a heading that contains only punctuation.
    public static let github = Self(rawValue: "github")
}

/// Produces unique heading IDs for one document.
///
/// The first heading with a base ID keeps it; later ones get `-1`, `-2`, and
/// so on, counted per base ID. The styles differ in what they remember, as
/// their reference implementations do:
///
/// - ``MarkdownHeadingIDStyle/github`` remembers every ID it returns, so the
///   IDs are always unique: after `Intro`, `Intro` (`intro-1`), a heading
///   `Intro-1` gets `intro-1-1`.
/// - ``MarkdownHeadingIDStyle/commonMarkGhPages`` remembers only base IDs, so
///   that heading gets `intro-1` a second time.
///
/// ```swift
/// var ids = MarkdownHeadingIDGenerator(style: .github)
/// ids.id(for: "Install")  // "install"
/// ids.id(for: "Install")  // "install-1"
/// ```
///
/// Create a new generator for each document.
public struct MarkdownHeadingIDGenerator: Sendable {
    /// The style this generator applies.
    public let style: MarkdownHeadingIDStyle
    private var counts: [String: Int] = [:]

    /// Creates a generator with no IDs used yet.
    /// - Parameter style: The ID rule.
    public init(style: MarkdownHeadingIDStyle) {
        self.style = style
    }

    /// Returns the next unique ID for a heading.
    ///
    /// - Parameter content: The heading content in the form the style
    ///   expects: rendered inner HTML for ``MarkdownHeadingIDStyle/commonMarkGhPages``,
    ///   plain text for ``MarkdownHeadingIDStyle/github``.
    /// - Returns: The base ID, or the base ID with a numeric suffix when it
    ///   was used before.
    public mutating func id(for content: String) -> String {
        let base = Self.baseID(for: content, style: style)
        guard style != .commonMarkGhPages else {
            if let count = counts[base] {
                counts[base] = count + 1
                return base + "-" + String(count + 1)
            }
            counts[base] = 0
            return base
        }
        var result = base
        while counts[result] != nil {
            let count = counts[base, default: 0] + 1
            counts[base] = count
            result = base + "-" + String(count)
        }
        counts[result] = 0
        return result
    }

    /// Returns the ID a style gives a heading, without disambiguation.
    ///
    /// - Parameters:
    ///   - content: The heading content in the form the style expects.
    ///   - style: The ID rule.
    /// - Returns: The base ID.
    public static func baseID(for content: String, style: MarkdownHeadingIDStyle) -> String {
        style == .commonMarkGhPages ? commonMarkGhPagesID(content) : githubID(content)
    }

    private static func commonMarkGhPagesID(_ content: String) -> String {
        var output = String.UnicodeScalarView()
        var atLineStart = true
        for scalar in content.unicodeScalars {
            let isLetter = scalar.isASCII && ((65...90).contains(scalar.value) || (97...122).contains(scalar.value))
            if atLineStart {
                guard isLetter else { continue }
                atLineStart = false
            } else if scalar == "\n" {
                atLineStart = true
                continue
            }
            if isLetter {
                output.append(Unicode.Scalar(isUppercaseASCII(scalar) ? scalar.value + 32 : scalar.value)!)
            } else if scalar.isASCII && (48...57).contains(scalar.value) || scalar == "-" {
                output.append(scalar)
            } else if scalar == " " {
                output.append("-")
            }
        }
        return output.isEmpty ? "section" : String(output)
    }

    private static func githubID(_ content: String) -> String {
        var output = String.UnicodeScalarView()
        for scalar in content.lowercased().unicodeScalars {
            if scalar == " " {
                output.append("-")
            } else if scalar == "-" || isWordScalar(scalar) {
                output.append(scalar)
            }
        }
        return String(output)
    }

    private static func isUppercaseASCII(_ scalar: Unicode.Scalar) -> Bool {
        (65...90).contains(scalar.value)
    }

    /// Onigmo's `\p{Word}`: alphabetic, marks, decimal digits, connector punctuation.
    private static func isWordScalar(_ scalar: Unicode.Scalar) -> Bool {
        if scalar.properties.isAlphabetic { return true }
        switch scalar.properties.generalCategory {
        case .nonspacingMark, .spacingMark, .enclosingMark, .decimalNumber, .connectorPunctuation:
            return true
        default:
            return false
        }
    }
}
