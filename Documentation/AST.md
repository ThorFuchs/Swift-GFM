# Read-only Swift AST

`MarkdownEngine.parse(_:)` parses with the engine's exact backend configuration
and returns a `MarkdownDocument: Sendable`. Its `source`, `configuration`, and
`root` are immutable. Each `MarkdownNode` has a typed `kind`, optional `range`,
and an ordered array of child nodes. The tree is a Swift-owned snapshot: no C
pointers or mutable C objects escape. The original source is retained so a
consumer can consult it, not because the AST is a lossless source serializer.

```swift
import SwiftGFM

let configuration = MarkdownConfiguration(extensions: .gfm, options: [.sourcePositions])
let engine = MarkdownEngine(configuration: configuration)
let document = try engine.parse("# Hello *Swift*\n")

struct TextCollector: MarkdownVisitor {
    var values: [String] = []
    mutating func visit(_ node: MarkdownNode) -> MarkdownWalkControl {
        if case let .text(value) = node.kind { values.append(value) }
        return .visitChildren
    }
}
var collector = TextCollector()
document.walk(&collector)
// collector.values == ["Hello ", "Swift"]
```

The visitor is called in depth-first preorder. Return `.skipChildren` to prune
the current subtree or `.stop` to end traversal. `document.walk { ... }` also
accepts a throwing closure. `MarkdownWalker` and `MarkdownNode.walk` can walk a
subtree. Traversal uses an explicit stack, and the visitor can maintain its own
state. Swift arrays have value semantics; mutating a caller's copy cannot change
the parsed node. Node values share immutable flat storage. Retaining any node
keeps the complete parsed tree's storage alive, and reading `children` creates
an array of child values. Releasing a deeply nested tree does not recursively
destroy a chain of child nodes.

## Mapping and scope

The adapter copies the actual C tree under the same lock as rendering. It does
not parse the backend's XML, which can contain XML-invalid characters and raw
attribute whitespace that a normal XML parser changes. The XML is a useful
independent comparison of fields that it serializes, but it is not a complete
representation of all C metadata. The AST also exposes C list tightness and
delimiter, code fence details, table alignments and task-list state. The
document and inline/block nodes, literals, link destination/title, lists,
headings, code, raw HTML, strikethrough, tables, task items and custom nodes have
explicit enum cases. Footnote definition/reference cases are available when
`.footnotes` is enabled. Their literals are backend values: a resolved
reference literal can be a generated number rather than the original label.

This cmark revision's type-string function returns `<unknown>` for its built-in
footnote nodes, so its XML output does not provide a valid XML tag for them.
The adapter recognizes the public C enum values directly. Unknown node kinds,
unexpected values, and invalid UTF-8 from backend node accessors cause an error
rather than being silently discarded. The adapter does not expose every
internal C field, such as footnote reference counters or C user data, and does
not promise a stable copy of internal data across backend revisions.

The tree is independent of swift-markdown and does not claim to equal the tree
produced by that library. It is not a promise that cmark implements all formal
GFM or CommonMark requirements. `render(_:as:)` still invokes cmark's renderers
on a fresh C parse. There is no API to rewrite or render a Swift AST; rendering
the original `document.source` is a separate parse, not rendering the snapshot.

## Optional typed math semantics

`MarkdownEngine.parseRecognizingMath(_:)` (1.2.0 and later) exposes math
leaves through `MarkdownNode.semanticKind` and `MarkdownNode.math`.
The existing `MarkdownNodeKind` catalogue is unchanged. See the
[mathematics guide](MATHEMATICS.md) for the exact profile, fallback kind,
source bytes and exclusions. Ordinary parsing remains the default.

## Source ranges

Enable `.sourcePositions` on the engine to obtain ranges. Otherwise `range` is
`nil`, because this cmark revision does not calculate all multiline inline
positions consistently without that option. Even with the option, some nodes
have no range. Coordinates are the backend's raw line and column values, with
an inclusive end. They are not Swift `String.Index` values; tabs, Unicode,
synthetic nodes, and zero or unusual coordinates require care. The package
does not claim ranges are lossless source slices or independently correct for
all inputs.

### Block byte ranges

With `.sourcePositions`, every block node (`MarkdownNodeKind.isBlock`) also
has `byteRange`: a half-open range of UTF-8 offsets into `document.source`
that slices the original bytes exactly, including CRLF, lone CR, multibyte
text, tabs and a byte order mark. `document.bytes(in:)` returns the slice and
`document.lineIndex` converts between lines, columns and offsets.

The range starts at the first syntax byte cmark reports for the block and ends
after its last content byte. Trailing blank lines and the final line ending,
which cmark folds into some blocks (loose list items, setext headings,
indented code), are excluded. These adjustments are applied on top of the raw
coordinates:

- a container (block quote, list, list item, footnote definition) ends with
  its last child, so lines that are blank inside nested containers, such as a
  lone `>`, are excluded;
- an indented code block starts four columns before its content (after any
  container prefix or list indentation) and ends with its last code line;
- a footnote definition starts at its `[^label]:`, not at its content;
- NUL bytes, which cmark reports as three-byte U+FFFD, are counted as one byte;
- the empty document has the empty range `0..<0`.

Known limits: a paragraph that begins with link reference definitions includes
those definitions, because cmark folds them into the paragraph; footnote
definitions are children at the end of the document, not in source order; the
document root covers the whole source. Ordinary inline nodes have no byte
range in this version, because cmark's inline coordinates are unreliable on
continuation lines.

Formulas from `parseRecognizingMath` are the exception. A display formula is a
block and its range runs from the opening `$$` through the closing `$$`. An
inline formula gets the range of its delimited spelling (`$x$`): the line is
counted from the end of its paragraph or heading, the position from the end of
that line, and the result must match the captured spelling byte for byte.
When it does not (for example a NUL in the formula's line), and always for
decoded table-cell formulas (`origin == .decodedTableCell`), `byteRange` is nil
rather than a guess.

### GitHub alerts

A top-level block quote whose first line is `[!NOTE]`, `[!TIP]`,
`[!IMPORTANT]`, `[!WARNING]` or `[!CAUTION]` (ASCII case-insensitive, nothing
else on the line) has `alert`. Its `kind` stays `.blockQuote` and its first
paragraph still holds the marker; `alert.markerInlineCount` says how many
leading inline children to skip, and `alert.markerByteRange` locates `[!TYPE]`
in the source. Alerts are recognized in every parse, with or without
`.sourcePositions`, and after a byte order mark. Escaped markers (`\[!NOTE]`),
text after the marker and block quotes nested in lists or other quotes are
ordinary block quotes; a marker without further content is still an alert.
`render(_:as:)` outputs alerts as ordinary block quotes. These rules follow
GitHub's documented behaviour and are pinned in `MarkdownAlertTests`.

## Concurrency and limits

`MarkdownEngine`, `MarkdownDocument`, `MarkdownNode`, kinds and metadata are
`Sendable`. Native parsing and conversion share the module's lock; traversal of
an already returned tree requires no C access or library lock. Optional
[resource limits](RESOURCE-LIMITS.md) can bound input bytes and Swift AST node
count or depth; these limits default to unlimited and do not bound cmark's own
allocation or execution time. A synchronous C call does not become cancellable
when invoked from a Swift task. The existing cmark allocator, raw HTML, URL
policy, and host security limitations also apply.

## Validation

CI compares the XML-visible projection, including raw source positions, with
the XML of an independently built pinned cmark-gfm for every upstream-enabled
spec example (670), once with each example's own extensions and once with all
five GFM extensions. Focused Swift tests cover footnotes, task-list state, list
and fence details, table alignments, malformed backend XML, and deeply nested
documents. These checks do not cover arbitrary inputs or every C-only field.
See [TESTING.md](TESTING.md) for the commands.
