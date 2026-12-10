// SPDX-License-Identifier: Apache-2.0

import Testing

@testable import SwiftGFM

@Test func viewMarkdownProfileParsesEverythingTheAppNeeds() throws {
    let source = "# T\n\n| a |\n| - |\n| $x$ |\n\n> [!TIP]\n> ok[^1]\n\n$$\ny\n\n[^1]: n\n"
    let document = try MarkdownParseProfile.viewMarkdownV1.parse(source)
    #expect(document.mathRecognitionEnabled)
    #expect(document.tableMathPolicy == .decodedCellContent)
    #expect(document.mathDiagnostics.map(\.code) == [.unclosedDisplay])
    var kinds: [String] = []
    document.walk { node in
        if let math = node.math { kinds.append("math:\(math.source)") }
        if let alert = node.alert { kinds.append("alert:\(alert.kind.rawValue)") }
        if case .footnoteDefinition = node.kind { kinds.append("footnote") }
        if node.kind.isBlock, node.byteRange == nil { kinds.append("missing-range") }
        return .visitChildren
    }
    #expect(kinds == ["math:$x$", "alert:tip", "footnote"])
}

@Test func profileIdentityNamesEveryTreeDeterminingSetting() {
    let profile = MarkdownParseProfile.viewMarkdownV1
    #expect(profile.identity.hasPrefix("swiftgfm-ast1-cmark27d942c8b0a6-"))
    #expect(profile.identity.hasSuffix("-math-cells-recover"))
    var strict = profile
    strict.mathRecovery = .strict
    var plain = profile
    plain.recognizesMath = false
    var limited = profile
    limited.configuration.limits = MarkdownResourceLimits(maximumInputUTF8Bytes: 10)
    let identities = [profile, strict, plain].map(\.identity)
    #expect(Set(identities).count == 3)
    #expect(limited.identity == profile.identity)
    #expect(!profile.configuration.extensions.contains(.tagFilter))
    var rendering = profile
    rendering.configuration.extensions.insert(.tagFilter)
    rendering.configuration.options.formUnion([.hardBreaks, .githubPreLanguage, .allowUnsafeHTML])
    #expect(rendering.identity == profile.identity)
}

@Test func profileWithoutMathMatchesThePlainParse() throws {
    let profile = MarkdownParseProfile(configuration: .gfm)
    #expect(try profile.parse("a $x$") == (try MarkdownEngine().parse("a $x$")))
}
