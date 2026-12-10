# Opt-in mathematics parsing

`MarkdownEngine.renderRecognizingMath(_:)` is an additional, HTML-only profile.
It requires SwiftGFM 1.1.0 or newer.
It recognizes selected dollar-delimited formulas during cmark parsing, before
Markdown inline interpretation, and returns a sequence of HTML pieces and math
occurrences. It does not render TeX, invoke KaTeX, or change `render(_:)` or
`parse(_:)`. The default SwiftGFM profile remains the pinned cmark backend.

```swift
let document = try MarkdownEngine().renderRecognizingMath("A $x^2$ example.\n")
for part in document.parts {
    switch part {
    case .html(let html):
        // Append this HTML piece to the document stream.
        print(html)
    case .math(let formula):
        // Pass formula.literal and formula.displayMode to a separate renderer.
        print(formula.literal, formula.source, formula.displayMode)
    }
}
```

The pieces together form a document stream; an individual HTML piece need not
be a complete HTML fragment. Formula positions are in HTML text or block
content, not attributes. `index` is zero-based document order. The caller is
responsible for the safety of any inserted renderer output. On a renderer
failure, escape `source` as HTML text before inserting it and report a
diagnostic. No caller callback runs while SwiftGFM holds its parser lock.

## Typed mathematical AST (unreleased)

```swift
let document = try MarkdownEngine().parseRecognizingMath("A $x^2$ example.\n")
document.walk { node in
    switch node.semanticKind {
    case .inlineMath(let formula):
        print("inline", formula.literal)
    case .displayMath(let formula):
        print("display", formula.literal)
    case .markdown(let kind):
        print(kind)
    }
    return .visitChildren
}
```

This additional API selects the identical recognition profile and copies the
actual C tree into immutable Swift storage. It does not render HTML, interpret
sentinels, scan the original source again, or invoke a typesetter. Each formula
is a leaf with `node.math` and `node.semanticKind`; its occurrence index follows
backend preorder (including footnote ordering). The existing
`MarkdownNodeKind` cases are unchanged. For a legacy consumer inspecting only
`kind`, recognized math has an inert custom inline/block kind whose enter
value is the captured delimited source and whose exit value is empty. This
is fallback data, not HTML to emit without escaping.

The original document source, configuration and all ordinary structural
nodes are retained. `mathRecognitionEnabled` distinguishes the opt-in AST;
`containsTablesWithoutMath` reports table presence in that profile. Formula
payloads preserve captured UTF-8 bytes, not editable ranges. Range values are
the existing raw backend coordinates, and synthetic inline math may lack them.
Input, AST node and AST depth limits apply to the new AST operation. The
ordinary `parse(_:)` and `render(_:as:)` remain unchanged. No automatic
whole-document fallback: a caller explicitly chooses the ordinary parse if
the math-aware profile throws. The HTML math profile remains available.

## Delimiters and precedence

- Inline math is one line between single `$` characters. The first and last
  content bytes must not be ASCII whitespace; `$$` is not an inline delimiter. A
  backslash-escaped closing dollar remains in the TeX. The first unescaped
  dollar must be a valid closer; a closer followed by an ASCII digit is not
  accepted. An unescaped backtick ends the search for a closer so a preceding
  unmatched dollar cannot consume a Markdown code span. These rules avoid some
  common currency ambiguities, but cannot semantically distinguish all prices
  from formulas. Markdown math is not part of the pinned GFM grammar and other
  parsers differ.
- Display math uses either a line containing an opening `$$` and a later line
  containing a closing `$$`, or a single line `$$expression$$`. The delimiter
  lines may have up to three leading spaces in the current Markdown container.
  The closing multiline line contains only the fence and whitespace. Lists and
  block quotes must retain their own continuation prefixes. By default an
  unclosed display block throws `MarkdownMathError.unclosedDisplay`; callers
  can fall back to the original `render(_:)` output for the whole document, or
  use per-formula recovery (below).
- Code spans, fenced or indented code blocks, raw HTML tokens, image
  descriptions and GFM table cells do not recognize math. Link text and
  headings can contain inline math; link destinations and titles are not
  parsed as math. Delimiters inside a code block are ordinary code.
- Table cells are deliberately excluded: cmark splits cells and unescapes pipes
  before inline extensions run, so the original TeX cannot be guaranteed there.
  `containsTablesWithoutMath` reports whether the document contains a table;
  it does not claim a table contained a formula. A raw `|` retains GFM's normal
  table-splitting meaning, even between dollar signs.

`literal` preserves the captured UTF-8 spelling, including backslashes and
entities. For multiline display math, it includes the original line endings
and removes Markdown container prefixes. `source` includes the delimiters for
fallback, similarly excluding the surrounding container prefixes and the line
ending after the closing delimiter. SwiftGFM accepts Swift strings, and rejects
NUL in this profile because cmark replaces it before extension callbacks.

Raw HTML must be disabled: `allowUnsafeHTML` is rejected so that a formula
cannot be emitted into an author-controlled HTML attribute, comment, script,
or other raw context. This restriction does not make the remaining HTML a
complete sanitizer. A bounded scan prevents unbounded repeated delimiter
search; exceeding the bound throws `MarkdownMathError.parserUnavailable`.
The usual engine input limits apply. AST projection limits do not constrain
rendering, and there is no hard memory or execution-time limit on cmark.

## Per-formula recovery

An editor sees half-typed documents all the time: one `$$` without its
closing fence should not cost the whole document its formulas. Pass
`recovery: .perFormula` to `parseRecognizingMath` or `renderRecognizingMath`:

```swift
let document = try engine.parseRecognizingMath(source, recovery: .perFormula)
for diagnostic in document.mathDiagnostics {
    // diagnostic.code == .unclosedDisplay, diagnostic.byteRange covers the `$$`
}
```

- **Unclosed display math.** The opener lines are collected and the source is
  parsed again with exactly those lines unable to open a display block. The
  opener and the lines it would have swallowed become ordinary Markdown; every
  other formula is kept. Disabling one opener can expose another (for example
  `> $$` that was content of the swallowed block), so this repeats; after three
  repeats, multi-line display math is switched off for the rest of that parse
  and single-line `$$x$$` formulas still work. Each disabled opener is reported
  once with the byte range of its `$$`. The extra parses happen only when an
  opener is unclosed.
- **NUL bytes** are accepted and reported once (`.nulInSource`, the first NUL).
  cmark replaces them with U+FFFD, so a formula containing one keeps the
  replaced spelling and has no verified byte range; block byte ranges stay
  exact.

`.strict` is the default and keeps the behaviour described above. Unsafe raw
HTML, resource limits and internal stream errors throw in both modes. The
diagnostic codes are stable strings, and new codes may be added in minor
versions.
