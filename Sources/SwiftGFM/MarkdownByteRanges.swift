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
/// count UTF-8 bytes from the start of the line.
public struct MarkdownLineIndex: Sendable, Hashable {
    private let starts: [Int]
    private let contentEnds: [Int]
    private let nulLines: Set<Int>
    /// The UTF-8 byte count of the indexed source.
    public let byteCount: Int

    /// Indexes the line structure of a source string in one pass.
    public init(_ source: String) {
        var starts = [0]
        var contentEnds: [Int] = []
        var nulLines = Set<Int>()
        let bytes = Array(source.utf8)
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
                nulLines.insert(starts.count)
            default:
                break
            }
            offset += 1
        }
        contentEnds.append(bytes.count)
        self.starts = starts
        self.contentEnds = contentEnds
        self.nulLines = nulLines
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
        var low = 0
        var high = starts.count - 1
        while low < high {
            let middle = (low + high + 1) / 2
            if starts[middle] <= offset { low = middle } else { high = middle - 1 }
        }
        return low + 1
    }

    /// Converts a cmark line and byte column to a byte offset of that character.
    ///
    /// cmark replaces each NUL byte with U+FFFD, which is three bytes long; the
    /// conversion undoes that shift when the source text is provided.
    public func byteOffset(line: Int, column: Int, in source: String? = nil) -> Int? {
        guard let start = lineStart(line), let end = lineEnd(line), column >= 1 else { return nil }
        var offset = start + column - 1
        if nulLines.contains(line), let source {
            offset = Self.correctForNul(Array(source.utf8)[start..<end], start: start, column: column)
        }
        return min(offset, end)
    }

    private static func correctForNul(_ line: ArraySlice<UInt8>, start: Int, column: Int) -> Int {
        var cmarkColumn = 1
        var offset = start
        for byte in line {
            if cmarkColumn >= column { break }
            cmarkColumn += byte == 0 ? 3 : 1
            offset += 1
        }
        return offset
    }

    func isBlank(line: Int, bytes: [UInt8]) -> Bool {
        guard let start = lineStart(line), let end = lineContentEnd(line) else { return true }
        return bytes[start..<end].allSatisfy { $0 == 0x20 || $0 == 0x09 }
    }

    /// Converts a backend block range to bytes, removing trailing blank lines
    /// and the final line ending that cmark folds into some container blocks.
    func blockByteRange(_ range: MarkdownSourceRange, kind: MarkdownNodeKind, bytes: [UInt8], source: String)
        -> MarkdownByteRange?
    {
        guard var lower = byteOffset(line: range.start.line, column: range.start.column, in: source) else {
            return nil
        }
        var upper: Int
        if range.end.column >= 1 {
            guard let last = byteOffset(line: range.end.line, column: range.end.column, in: source) else {
                return nil
            }
            upper = min(last + 1, lineContentEnd(range.end.line) ?? last + 1)
        } else {
            // Column zero marks the start of `end.line`: the block ends with the
            // previous line. Walk back over blank lines to the last content line.
            var line = min(range.end.line, lineCount + 1) - 1
            while line > range.start.line, isBlank(line: line, bytes: bytes) { line -= 1 }
            guard line >= 1, let end = lineContentEnd(line) else { return nil }
            upper = end
        }
        if case .document = kind { return MarkdownByteRange(lowerBound: 0, upperBound: byteCount) }
        if case .codeBlock(_, _, nil) = kind, let lineStart = lineStart(range.start.line),
            bytes[lineStart..<lower].allSatisfy({ $0 == 0x20 || $0 == 0x09 })
        {
            // An indented code block's first-line indentation is part of its syntax.
            lower = lineStart
        }
        if case .footnoteDefinition = kind, let lineStart = lineStart(range.start.line) {
            // cmark starts a footnote definition at its content; include the label.
            if let label = bytes[lineStart..<lower].lastIndex(of: 0x5B) { lower = label }
        }
        if upper < lower { upper = lower }
        return MarkdownByteRange(lowerBound: lower, upperBound: min(upper, byteCount))
    }
}

/// Where cmark's inline parser found a formula inside its block's inline text.
struct MarkdownMathChunkLocation: Sendable, Hashable {
    let line: Int
    let column: Int
    let lineLength: Int
}

extension MarkdownLineIndex {
    /// Recovers a single-line formula's source bytes from its inline-text location.
    ///
    /// The block's inline text omits container prefixes and indentation, so the
    /// candidate offsets are checked against the captured spelling; an
    /// unverifiable formula gets no range rather than a guessed one.
    func inlineMathByteRange(
        _ math: MarkdownMathOccurrence, location: MarkdownMathChunkLocation, in block: MarkdownByteRange,
        bytes: [UInt8]
    ) -> MarkdownByteRange? {
        let spelling = Array(math.source.utf8)
        guard !spelling.isEmpty, let firstLine = line(containing: block.lowerBound) else { return nil }
        let sourceLine = firstLine + location.line
        guard let lineStart = lineStart(sourceLine), let contentEnd = lineContentEnd(sourceLine) else { return nil }
        func verified(_ offset: Int) -> MarkdownByteRange? {
            guard offset >= max(lineStart, block.lowerBound),
                offset + spelling.count <= min(contentEnd, block.upperBound),
                bytes[offset..<offset + spelling.count].elementsEqual(spelling)
            else { return nil }
            return MarkdownByteRange(lowerBound: offset, upperBound: offset + spelling.count)
        }
        var candidates = [contentEnd - location.lineLength + location.column]
        if location.line == 0 { candidates.insert(block.lowerBound + location.column, at: 0) }
        for candidate in candidates {
            if let range = verified(candidate) { return range }
        }
        // The inline text can differ from the source line at both ends (ATX
        // closing sequences, stripped trailing spaces). Accept a unique match.
        let lower = max(lineStart, block.lowerBound)
        let upper = min(contentEnd, block.upperBound)
        guard upper - lower >= spelling.count else { return nil }
        var found: MarkdownByteRange?
        for offset in lower...(upper - spelling.count) where bytes[offset] == spelling[0] {
            guard let range = verified(offset) else { continue }
            if found != nil { return nil }
            found = range
        }
        return found
    }
}

extension MarkdownLineIndex {
    /// The `$$` of a display opener on a one-based line, or the line's content.
    func openerRange(line: Int, bytes: [UInt8]) -> MarkdownByteRange? {
        guard let start = lineStart(line), let end = lineContentEnd(line) else { return nil }
        var offset = start
        while offset + 1 < end {
            if bytes[offset] == UInt8(ascii: "$"), bytes[offset + 1] == UInt8(ascii: "$") {
                return MarkdownByteRange(lowerBound: offset, upperBound: offset + 2)
            }
            offset += 1
        }
        return MarkdownByteRange(lowerBound: start, upperBound: end)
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
