// SPDX-License-Identifier: Apache-2.0

/// A GitHub alert: a top-level block quote whose first line is `[!TYPE]`.
///
/// ```markdown
/// > [!WARNING]
/// > Back up your data first.
/// ```
///
/// Recognition rules, pinned by tests:
/// - the block quote is a direct child of the document (alerts are not
///   recognized inside lists, other block quotes or footnotes);
/// - its first child is a paragraph whose first line, in the source, is
///   `[!TYPE]` with nothing else but whitespace; TYPE is `NOTE`, `TIP`,
///   `IMPORTANT`, `WARNING` or `CAUTION`, ASCII case-insensitive;
/// - an escaped marker (`\[!NOTE]`) or text after the marker on the same
///   line makes it an ordinary block quote;
/// - a marker without further content is still an alert.
public struct MarkdownAlert: Sendable, Hashable {
    /// The alert type. Stable lowercase strings; new types may be added.
    public struct Kind: RawRepresentable, Sendable, Hashable {
        /// The lowercase type name, such as `note`.
        public let rawValue: String
        /// Creates a type from its lowercase name.
        public init(rawValue: String) { self.rawValue = rawValue }

        /// `[!NOTE]`
        public static let note = Self(rawValue: "note")
        /// `[!TIP]`
        public static let tip = Self(rawValue: "tip")
        /// `[!IMPORTANT]`
        public static let important = Self(rawValue: "important")
        /// `[!WARNING]`
        public static let warning = Self(rawValue: "warning")
        /// `[!CAUTION]`
        public static let caution = Self(rawValue: "caution")

        static let all: [Self] = [.note, .tip, .important, .warning, .caution]
    }

    /// The alert type.
    public let kind: Kind
    /// The `[!TYPE]` bytes in ``MarkdownDocument/source``. Available with or
    /// without `.sourcePositions`.
    public let markerByteRange: MarkdownByteRange
    /// How many leading inline children of the first paragraph form the
    /// marker, including the line break after it. Renderers skip these.
    public let markerInlineCount: Int
}

/// Recognizes an alert from a completed top-level block quote's records.
func recognizeAlert(
    children: [Int], records: [MarkdownNodeRecord], startLine: Int, lines: MarkdownLineIndex, bytes: [UInt8]
) -> MarkdownAlert? {
    guard let first = children.first, records[first].kind == .paragraph else { return nil }
    // The paragraph's first line, as text nodes up to the first line break.
    var text = ""
    var count = 0
    for child in records[first].children {
        count += 1
        switch records[child].kind {
        case .text(let literal): text += literal
        case .softBreak, .lineBreak: break
        default: return nil
        }
        if records[child].kind == .softBreak || records[child].kind == .lineBreak { break }
    }
    guard text.hasPrefix("[!"), text.hasSuffix("]"),
        let kind = MarkdownAlert.Kind.all.first(where: { "[!\($0.rawValue)]" == text.lowercased() })
    else { return nil }
    // The AST cannot tell `\[!NOTE]` from `[!NOTE]`; the source line can.
    guard let start = lines.lineStart(startLine), let end = lines.lineContentEnd(startLine) else { return nil }
    var offset = start
    // A byte order mark precedes the first line's content.
    if startLine == 1, end - offset >= 3, bytes[offset..<offset + 3].elementsEqual([0xEF, 0xBB, 0xBF]) { offset += 3 }
    func skipSpaces(_ limit: Int) {
        var skipped = 0
        while skipped < limit, offset < end, bytes[offset] == UInt8(ascii: " ") {
            offset += 1
            skipped += 1
        }
    }
    skipSpaces(3)
    guard offset < end, bytes[offset] == UInt8(ascii: ">") else { return nil }
    offset += 1
    if offset < end, bytes[offset] == UInt8(ascii: " ") || bytes[offset] == UInt8(ascii: "\t") { offset += 1 }
    skipSpaces(3)
    let marker = Array(text.utf8)
    guard offset + marker.count <= end, bytes[offset..<offset + marker.count].elementsEqual(marker),
        bytes[(offset + marker.count)..<end].allSatisfy({ $0 == UInt8(ascii: " ") || $0 == UInt8(ascii: "\t") })
    else { return nil }
    return MarkdownAlert(
        kind: kind, markerByteRange: MarkdownByteRange(lowerBound: offset, upperBound: offset + marker.count),
        markerInlineCount: count)
}
