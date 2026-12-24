// SPDX-License-Identifier: Apache-2.0

import SwiftGFM
import Testing

@Suite("Heading IDs")
struct MarkdownHeadingIDTests {
    /// One document's headings in order, with the IDs produced by
    /// jekyll-commonmark-ghpages 0.5.1 (`generate_id`, Ruby 3.3.6) and by
    /// github-slugger 2.0.0 (Node.js 22).
    static let reference: [(input: String, commonMarkGhPages: String, github: String)] = [
        ("Hello World", "hello-world", "hello-world"),
        ("1. Intro &amp; more", "intro-amp-more", "1-intro-amp-more"),
        ("Hello World", "hello-world-1", "hello-world-1"),
        ("Ünïcödé Straße!", "ncd-strae", "ünïcödé-straße"),
        ("", "section", ""),
        ("   ", "section-1", "---"),
        ("123", "section-2", "123"),
        ("-leading dash", "leading-dash", "-leading-dash"),
        ("Hello <em>World</em>", "hello-emworldem", "hello-emworldem"),
        ("<code>foo()</code> bar", "codefoocode-bar", "codefoocode-bar"),
        ("a\n1b", "ab", "a1b"),
        ("Ça va?", "a-va", "ça-va"),
        ("日本語 タイトル", "section-3", "日本語-タイトル"),
        ("foo_bar-baz", "foobar-baz", "foo_bar-baz"),
        ("  spaced  out  ", "spaced--out--", "--spaced--out--"),
        ("Hello World", "hello-world-2", "hello-world-2"),
        ("section", "section-4", "section"),
        ("Hello World-1", "hello-world-1", "hello-world-1-1"),
        ("Émoji 🎉 party", "moji--party", "émoji--party"),
        ("İstanbul ǅemal", "stanbul-emal", "i̇stanbul-ǆemal"),
        ("x---y", "x---y", "x---y"),
        ("Tab\there", "tabhere", "tabhere"),
        ("ÀB", "b", "àb"),
        ("d́e", "de", "d́e"),
        ("C++ & C#", "c--c", "c--c"),
        ("a²b", "ab-1", "ab"),
        ("x½ y", "x-y", "x-y"),
        ("Ⅻ roman", "roman", "ⅻ-roman"),
        ("price $5", "price-5", "price-5"),
        ("a·b", "ab-2", "ab-1"),
        ("em—dash", "emdash", "emdash"),
        ("a‿b", "ab-3", "a‿b"),
        ("zw‍j", "zwj", "zwj"),
        ("ᎠᏍ", "section-5", "ꭰꮝ"),
        ("Hello World-1", "hello-world-1-1", "hello-world-1-2"),
        ("hello-world-1", "hello-world-1-2", "hello-world-1-3"),
        ("snake_case_Name", "snakecasename", "snake_case_name"),
        ("ŉ", "section-6", "ŉ"),
        ("ǅ", "section-7", "ǆ"),
        ("Σίσυφος", "section-8", "σίσυφος"),
        ("ﬁle", "le", "ﬁle"),
        ("«quoted»", "quoted", "quoted"),
        ("ab­cd", "abcd", "abcd"),
        ("x̃y", "xy", "x̃y"),
        ("１２３", "section-9", "１２３"),
        ("٣٤", "section-10", "٣٤"),
    ]

    @Test func commonMarkGhPagesMatchesReference() {
        var ids = MarkdownHeadingIDGenerator(style: .commonMarkGhPages)
        for row in Self.reference {
            #expect(ids.id(for: row.input) == row.commonMarkGhPages, "\(row.input)")
        }
    }

    @Test func githubMatchesReference() {
        var ids = MarkdownHeadingIDGenerator(style: .github)
        for row in Self.reference {
            #expect(ids.id(for: row.input) == row.github, "\(row.input)")
        }
    }

    @Test func baseIDDoesNotDisambiguate() {
        #expect(MarkdownHeadingIDGenerator.baseID(for: "Intro", style: .github) == "intro")
        #expect(MarkdownHeadingIDGenerator.baseID(for: "Intro", style: .github) == "intro")
        #expect(MarkdownHeadingIDGenerator.baseID(for: "", style: .commonMarkGhPages) == "section")
    }

    @Test func generatorsAreIndependent() {
        var first = MarkdownHeadingIDGenerator(style: .github)
        var second = MarkdownHeadingIDGenerator(style: .github)
        #expect(first.id(for: "A") == "a")
        #expect(second.id(for: "A") == "a")
        #expect(first.id(for: "A") == "a-1")
    }

    @Test func styleNamesAreStable() {
        #expect(MarkdownHeadingIDStyle.github.rawValue == "github")
        #expect(MarkdownHeadingIDStyle.commonMarkGhPages.rawValue == "commonmark-ghpages")
    }
}
