# Opt-in mathematics parsing

SwiftGFM can recognize dollar-delimited formulas during cmark parsing, before
Markdown inline interpretation. Math is not part of the pinned GFM grammar, so
it is always opt-in: `render(_:as:)` and `parse(_:)` never recognize it. The
math APIs do not render TeX; they hand each formula to the caller.

| API | Since | Result |
| --- | --- | --- |
| `renderRecognizingMath(_:)` | 1.1.0 | HTML pieces and formulas in document order |
| `parseRecognizingMath(_:)` | 1.2.0 | the AST, with formula nodes |
| `tableCells: .decodedCellContent` | 1.2.0 | also inline math in table cells |
| `recovery: .perFormula` | 1.3.0 | problems degrade single formulas, not the call |

## HTML stream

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

## Typed AST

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

This selects the same recognition rules as the HTML stream and copies the C
tree into immutable Swift storage; it does not render HTML or scan the source
again. Each formula is a leaf with `node.math` and `node.semanticKind`; its
occurrence index follows backend preorder (including footnote ordering). The
`MarkdownNodeKind` cases are unchanged: a consumer that inspects only `kind`
sees an inert custom inline or block whose enter value is the captured
delimited source and whose exit value is empty. That is fallback data, not
HTML to emit without escaping.

The document keeps its source, configuration and all ordinary nodes.
`mathRecognitionEnabled` marks this profile. Source ranges are cmark's raw
coordinates and are absent for inline formulas. With `.sourcePositions`,
formulas also have a `byteRange`: a display formula covers both fences, an
inline formula its delimited spelling when that spelling is verified in the
source line; see [byte ranges](AST.md#block-byte-ranges). Input, AST node and
AST depth limits apply.

## Delimiters and precedence

- Inline math is one line between single `$` characters. The first and last
  content bytes must not be ASCII whitespace; `$$` is not an inline delimiter. A
  backslash-escaped closing dollar remains in the TeX. The first unescaped
  dollar must be a valid closer; a closer followed by an ASCII digit is not
  accepted. An unescaped backtick ends the search for a closer so a preceding
  unmatched dollar cannot consume a Markdown code span. These rules avoid some
  common currency ambiguities, but cannot semantically distinguish all prices
  from formulas. Other Markdown parsers differ.
- Display math uses either a line containing an opening `$$` and a later line
  containing a closing `$$`, or a single line `$$expression$$`. The delimiter
  lines may have up to three leading spaces in the current Markdown container.
  The closing line contains only the fence and whitespace. Lists and block
  quotes must retain their own continuation prefixes. Display math does not
  change whether a list is tight or loose.
- Code spans, fenced or indented code blocks, raw HTML tokens and image
  descriptions do not recognize math. Link text and headings can contain inline
  math; link destinations and titles are not parsed as math.

`literal` preserves the captured UTF-8 spelling, including backslashes and
entities. For multiline display math, it includes the original line endings
and removes Markdown container prefixes. `source` includes the delimiters for
fallback, similarly excluding the surrounding container prefixes and the line
ending after the closing delimiter.

## Table cells

Table cells are excluded by default: cmark's table extension splits cells and
decodes escaped pipes before inline extensions run, so the original spelling
cannot be guaranteed there. `containsTablesWithoutMath` reports that the
document has a table in this default; it does not claim that a cell held a
formula.

Pass `tableCells: .decodedCellContent` to recognize inline math in the
backend's decoded cell text:

```swift
let document = try engine.parseRecognizingMath(source, tableCells: .decodedCellContent)
```

GFM cell splitting takes precedence: an unescaped `|` is a column delimiter
even between dollar signs, and an escaped `\|` becomes a literal `|` in the
TeX. Display math is not recognized in cells. Such formulas have
`origin == .decodedTableCell`, and no `byteRange`, because their spelling is not
a substring of the source.

## Errors and recovery

Raw HTML must be disabled: `allowUnsafeHTML` is rejected with
`MarkdownMathError.unsafeHTML`, so that a formula cannot be emitted into an
author-controlled HTML attribute, comment, script or other raw context. This
does not make the remaining HTML a complete sanitizer. A bounded scan prevents
unbounded delimiter search; exceeding it throws `parserUnavailable`. Engine
input limits apply; there is no hard memory or execution-time limit on cmark.

Two problems concern individual formulas. Calls without a `recovery:` argument
(and `recovery: .strict`) fail the whole call for them:

- an unclosed display opener throws `MarkdownMathError.unclosedDisplay`;
- a NUL byte throws `MarkdownMathError.nulInSource`, because cmark replaces it
  with U+FFFD before extension callbacks.

An editor sees half-typed documents all the time, so pass
`recovery: .perFormula` to keep the rest of the document:

```swift
let document = try engine.parseRecognizingMath(source, recovery: .perFormula)
for diagnostic in document.mathDiagnostics {
    // diagnostic.code, and diagnostic.byteRange of the `$$` or NUL
}
```

- **Unclosed display math.** The opener lines are collected and the source is
  parsed again with exactly those lines unable to open a display block. The
  opener and the lines it would have swallowed become ordinary Markdown; every
  other formula is kept, and each opener is reported as `.unclosedDisplay`.
  Disabling one opener can expose another (for example `> $$` that was content
  of the swallowed block), so this repeats. After three repeats, multi-line
  openers from the first still-unclosed one on are not recognized, reported
  once as `.multilineDisplayStopped`; formulas before it and single-line
  `$$x$$` formulas are unaffected. A parse therefore runs cmark at most five
  times, and more than once only when an opener is unclosed.
- **NUL bytes** are accepted and reported once as `.nulInSource`, with the
  range of the first NUL. A formula containing one keeps the replaced spelling
  and has no byte range; block byte ranges stay exact.

Diagnostics are in document order. Their codes are stable strings, and new
codes may be added in minor versions. Unsafe raw HTML, resource limits and
internal stream errors throw in both modes.
