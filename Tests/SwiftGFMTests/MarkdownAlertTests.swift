// SPDX-License-Identifier: Apache-2.0

import Testing

@testable import SwiftGFM

private func alerts(_ source: String, positions: Bool = true) throws -> [MarkdownAlert?] {
    let options: MarkdownOptions = positions ? [.sourcePositions] : []
    let document = try MarkdownEngine(configuration: MarkdownConfiguration(extensions: .gfm, options: options))
        .parse(source)
    var result: [MarkdownAlert?] = []
    document.walk { node in
        if node.kind == .blockQuote { result.append(node.alert) }
        return .visitChildren
    }
    return result
}

@Test func alertsAreRecognizedWithEveryType() throws {
    for (name, kind) in [
        ("NOTE", MarkdownAlert.Kind.note), ("tip", .tip), ("Important", .important), ("WARNING", .warning),
        ("caution", .caution),
    ] {
        let found = try alerts("> [!\(name)]\n> Body *x*\n")
        #expect(found.map { $0?.kind } == [kind])
        #expect(found.first??.markerByteRange == MarkdownByteRange(lowerBound: 2, upperBound: 5 + name.utf8.count))
        #expect(found.first??.markerInlineCount == 2)
    }
}

@Test func alertMarkerMayBeFollowedByBlocksOrNothing() throws {
    #expect(try alerts("> [!NOTE]\n>\n> para\n").map { $0?.markerInlineCount } == [1])
    #expect(try alerts("> [!NOTE]\n> # H\n").map { $0?.kind } == [.note])
    #expect(try alerts("> [!NOTE]\n").map { $0?.kind } == [.note])
    #expect(try alerts("> [!tip]  \n> a\n").map { $0?.markerInlineCount } == [2])
    #expect(try alerts("  >   [!NOTE]\r\n> a\r\n").map { $0?.markerByteRange.lowerBound } == [6])
}

@Test func lookalikesAreOrdinaryBlockQuotes() throws {
    #expect(try alerts("> \\[!NOTE]\n> a\n") == [nil])
    #expect(try alerts("> [!NOTE] extra\n> a\n") == [nil])
    #expect(try alerts("> [!INFO]\n> a\n") == [nil])
    #expect(try alerts("> text\n> [!NOTE]\n") == [nil])
    #expect(try alerts(">     [!NOTE]\n") == [nil])
    #expect(try alerts("> `[!NOTE]`\n") == [nil])
    #expect(try alerts("- > [!NOTE]\n  > a\n") == [nil])
    #expect(try alerts("> > [!NOTE]\n> > a\n") == [nil, nil])
}

@Test func alertsDoNotNeedSourcePositions() throws {
    #expect(try alerts("> [!WARNING]\n> a\n", positions: false).map { $0?.kind } == [.warning])
    #expect(try alerts("> \\[!WARNING]\n> a\n", positions: false) == [nil])
}

@Test func alertsAppearInTheMathAST() throws {
    let document = try MarkdownEngine(configuration: MarkdownConfiguration(extensions: .gfm))
        .parseRecognizingMath("> [!NOTE]\n> $x$\n")
    #expect(document.root.children.first?.alert?.kind == .note)
}

@Test func alertAfterByteOrderMark() throws {
    #expect(try alerts("\u{FEFF}> [!NOTE]\n> x\n").map { $0?.markerByteRange.lowerBound } == [5])
    #expect(try alerts("\u{FEFF}> [!NOTE]\n> x\n", positions: false).map { $0?.kind } == [.note])
}
