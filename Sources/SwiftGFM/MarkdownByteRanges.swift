// SPDX-License-Identifier: Apache-2.0

/// A half-open range of UTF-8 byte offsets into ``MarkdownDocument/source``.
///
/// Offsets count bytes of `source.utf8`, including any byte order mark, and
/// can be used to slice the original bytes exactly.
public struct MarkdownByteRange: Sendable, Hashable {
    /// The offset of the first byte in the range.
    public let lowerBound: Int
    /// The offset just past the last byte in the range.
    public let upperBound: Int

    /// Creates a range; `upperBound` must not be smaller than `lowerBound`.
    public init(lowerBound: Int, upperBound: Int) {
        precondition(lowerBound >= 0 && upperBound >= lowerBound, "invalid byte range")
        self.lowerBound = lowerBound
        self.upperBound = upperBound
    }

    /// The number of bytes in the range.
    public var count: Int { upperBound - lowerBound }

    /// Whether the range contains no bytes.
    public var isEmpty: Bool { lowerBound == upperBound }

    /// The range as a Swift range of offsets.
    public var offsets: Range<Int> { lowerBound..<upperBound }
}

/// Line starts of a source string, using cmark's line endings: LF, CRLF and lone CR.
///
/// Lines and columns are one-based, as in ``MarkdownSourcePosition``. Columns
/// count UTF-8 bytes from the start of the line, as cmark does after replacing
/// each NUL byte with the three-byte U+FFFD.
public struct MarkdownLineIndex: Sendable, Hashable {
    private let starts: [Int]
    private let contentEnds: [Int]
    /// Offsets of NUL bytes, ascending.
    private let nulOffsets: [Int]
    /// The UTF-8 byte count of the indexed source.
    public let byteCount: Int

    /// Indexes the line structure of a source string in one pass.
    public init(_ source: String) {
        self.init(bytes: Array(source.utf8))
    }

    init(bytes: [UInt8]) {
        var starts = [0]
        var contentEnds: [Int] = []
        var nulOffsets: [Int] = []
        var offset = 0
        while offset < bytes.count {
            switch bytes[offset] {
            case 0x0A:
                contentEnds.append(offset)
                starts.append(offset + 1)
            case 0x0D:
                contentEnds.append(offset)
                if offset + 1 < bytes.count, bytes[offset + 1] == 0x0A { offset += 1 }
                starts.append(offset + 1)
            case 0x00:
                nulOffsets.append(offset)
            default:
                break
            }
            offset += 1
        }
        contentEnds.append(bytes.count)
        self.starts = starts
        self.contentEnds = contentEnds
        self.nulOffsets = nulOffsets
        self.byteCount = bytes.count
    }

    /// The number of lines; a trailing line ending starts a final empty line.
    public var lineCount: Int { starts.count }

    /// The byte offset where a one-based line starts, or nil when out of range.
    public func lineStart(_ line: Int) -> Int? {
        guard line >= 1, line <= starts.count else { return nil }
        return starts[line - 1]
    }

    /// The byte offset where a line's content ends, before its line ending.
    public func lineContentEnd(_ line: Int) -> Int? {
        guard line >= 1, line <= starts.count else { return nil }
        return contentEnds[line - 1]
    }

    /// The byte offset just after a line's line ending, or the source end.
    public func lineEnd(_ line: Int) -> Int? {
        guard line >= 1, line <= starts.count else { return nil }
        return line < starts.count ? starts[line] : byteCount
    }

    /// The one-based line containing a byte offset; the source end belongs to the last line.
    public func line(containing offset: Int) -> Int? {
        guard offset >= 0, offset <= byteCount else { return nil }
        return Self.lastIndex(in: starts, notAfter: offset).map { $0 + 1 }
    }

    /// Converts a cmark line and byte column to the byte offset of that character.
    ///
    /// cmark counts each NUL byte as the three bytes of U+FFFD; the conversion
    /// undoes that shift. The result is clamped to the end of the line.
    public func byteOffset(line: Int, column: Int) -> Int? {
        guard let start = lineStart(line), let end = lineEnd(line), column >= 1 else { return nil }
        var offset = start + column - 1
        var nul = (Self.lastIndex(in: nulOffsets, notAfter: start - 1) ?? -1) + 1
        while nul < nulOffsets.count, nulOffsets[nul] < min(offset, end) {
            offset -= 2
            nul += 1
        }
        return min(max(offset, start), end)
    }

    /// The index of the last element not greater than `value` in an ascending array.
    private static func lastIndex(in values: [Int], notAfter value: Int) -> Int? {
        var low = 0
        var high = values.count
        while low < high {
            let middle = (low + high) / 2
            if values[middle] <= value { low = middle + 1 } else { high = middle }
        }
        return low == 0 ? nil : low - 1
    }

    func isBlank(line: Int, bytes: [UInt8]) -> Bool {
        guard let start = lineStart(line), let end = lineContentEnd(line) else { return true }
        return bytes[start..<end].allSatisfy { $0 == 0x20 || $0 == 0x09 }
    }

    /// Converts a backend block range to bytes, removing trailing blank lines
    /// and the final line ending that cmark folds into some blocks. Containers
    /// are further clamped to their children by the AST conversion.
    func blockByteRange(_ range: MarkdownSourceRange, kind: MarkdownNodeKind, bytes: [UInt8]) -> MarkdownByteRange? {
        if case .document = kind { return MarkdownByteRange(lowerBound: 0, upperBound: byteCount) }
        guard var lower = byteOffset(line: range.start.line, column: range.start.column) else { return nil }
        var upper: Int
        if case .codeBlock(let literal, _, nil) = kind {
            // An indented code block holds one literal line per source line;
            // cmark's end position also covers trailing blank lines.
            let utf8 = Array(literal.utf8)
            var lines = 0
            for (index, byte) in utf8.enumerated()
            where byte == 0x0A || (byte == 0x0D && (index + 1 == utf8.count || utf8[index + 1] != 0x0A)) {
                lines += 1
            }
            if let last = utf8.last, last != 0x0A, last != 0x0D { lines += 1 }
            lower = Self.indentedCodeStart(lower, lineStart: lineStart(range.start.line) ?? lower, bytes: bytes)
            guard let end = lineContentEnd(range.start.line + max(lines, 1) - 1) else { return nil }
            upper = end
        } else if range.end.column >= 1 {
            guard let last = byteOffset(line: range.end.line, column: range.end.column),
                let end = lineContentEnd(range.end.line)
            else { return nil }
            upper = min(last + 1, end)
        } else {
            // Column zero marks the start of `end.line`: the block ends with the
            // previous line. Walk back over blank lines to the last content line.
            var line = min(range.end.line, lineCount + 1) - 1
            while line > range.start.line, isBlank(line: line, bytes: bytes) { line -= 1 }
            guard line >= 1, let end = lineContentEnd(line) else { return nil }
            upper = end
        }
        if case .footnoteDefinition = kind, let lineStart = lineStart(range.start.line) {
            // cmark starts a footnote definition at its content; include the label.
            if let label = bytes[lineStart..<lower].lastIndex(of: 0x5B) { lower = label }
        }
        return MarkdownByteRange(lowerBound: lower, upperBound: max(upper, lower))
    }

    /// An indented code block's four columns of indentation are part of its
    /// syntax; container prefixes and list indentation before them are not.
    private static func indentedCodeStart(_ content: Int, lineStart: Int, bytes: [UInt8]) -> Int {
        var offset = content
        var columns = 0
        while columns < 4, offset > lineStart {
            let byte = bytes[offset - 1]
            if byte == 0x20 {
                columns += 1
            } else if byte == 0x09 {
                columns = 4
            } else {
                break
            }
            offset -= 1
        }
        return offset
    }
}

/// Where cmark's inline parser found a formula inside its block's inline text.
struct MarkdownMathChunkLocation {
    /// Zero-based line within the inline text.
    let line: Int
    /// Bytes from the start of that line to the formula.
    let column: Int
    /// Length in bytes of that line of inline text.
    let lineLength: Int
    /// Number of lines of inline text.
    let lineCount: Int
}

extension MarkdownLineIndex {
    /// Recovers a single-line formula's source bytes from its inline-text location.
    ///
    /// A block's inline text holds its last source lines one for one (link
    /// reference definitions at the start are removed), without container
    /// prefixes or indentation. The line is therefore counted from the block's
    /// end and the formula from the line's end: the source line's content end,
    /// or for the last line its end with trailing whitespace (and an ATX closing
    /// sequence) removed. The candidate must match the captured spelling byte
    /// for byte; otherwise the formula gets no range rather than a guessed one.
    func inlineMathByteRange(
        _ math: MarkdownMathOccurrence, location: MarkdownMathChunkLocation, in block: MarkdownByteRange,
        heading: Bool, bytes: [UInt8]
    ) -> MarkdownByteRange? {
        let spelling = Array(math.source.utf8)
        guard !spelling.isEmpty, !block.isEmpty, let blockLast = line(containing: block.upperBound - 1) else {
            return nil
        }
        let fromEnd = location.lineCount - 1 - location.line
        let isLast = fromEnd == 0
        // A setext heading's content ends on the line before its underline.
        for lastContentLine in heading ? [blockLast, blockLast - 1] : [blockLast] {
            let sourceLine = lastContentLine - fromEnd
            guard let start = lineStart(sourceLine), let contentEnd = lineContentEnd(sourceLine) else { continue }
            var ends = [contentEnd]
            if isLast {
                let trimmed = Self.trimmingWhitespace(contentEnd, after: start, bytes: bytes)
                ends = [trimmed]
                if heading, let closed = Self.removingClosingSequence(trimmed, after: start, bytes: bytes) {
                    ends.insert(closed, at: 0)
                }
            }
            for end in ends {
                let offset = end - location.lineLength + location.column
                guard offset >= max(start, block.lowerBound), offset + spelling.count <= min(end, block.upperBound),
                    bytes[offset..<offset + spelling.count].elementsEqual(spelling)
                else { continue }
                return MarkdownByteRange(lowerBound: offset, upperBound: offset + spelling.count)
            }
        }
        return nil
    }

    private static func trimmingWhitespace(_ end: Int, after start: Int, bytes: [UInt8]) -> Int {
        var end = end
        while end > start, bytes[end - 1] == 0x20 || bytes[end - 1] == 0x09 { end -= 1 }
        return end
    }

    /// The end of an ATX heading's content before an optional closing `#` sequence.
    private static func removingClosingSequence(_ end: Int, after start: Int, bytes: [UInt8]) -> Int? {
        var hashes = end
        while hashes > start, bytes[hashes - 1] == UInt8(ascii: "#") { hashes -= 1 }
        guard hashes < end, hashes > start, bytes[hashes - 1] == 0x20 || bytes[hashes - 1] == 0x09 else {
            return nil
        }
        return trimmingWhitespace(hashes, after: start, bytes: bytes)
    }

    /// The `$$` of a display opener on a one-based line.
    func openerRange(line: Int, bytes: [UInt8]) -> MarkdownByteRange? {
        guard let start = lineStart(line), let end = lineContentEnd(line), end - start >= 2 else { return nil }
        for offset in start..<(end - 1)
        where bytes[offset] == UInt8(ascii: "$") && bytes[offset + 1] == UInt8(ascii: "$") {
            return MarkdownByteRange(lowerBound: offset, upperBound: offset + 2)
        }
        return nil
    }
}

extension MarkdownNodeKind {
    /// Whether the node is a block-level container or leaf rather than inline content.
    public var isBlock: Bool {
        switch self {
        case .document, .blockQuote, .list, .listItem, .taskListItem, .codeBlock, .htmlBlock, .customBlock,
            .paragraph, .heading, .thematicBreak, .table, .tableRow, .tableCell, .footnoteDefinition:
            return true
        case .text, .softBreak, .lineBreak, .code, .htmlInline, .customInline, .emphasis, .strong, .link, .image,
            .strikethrough, .footnoteReference:
            return false
        }
    }
}
