# Optional math-aware parsing

Recognize selected dollar-delimited formulas before Markdown inline parsing.
``MarkdownEngine/renderRecognizingMath(_:)`` requires SwiftGFM 1.1.0 or newer.

``MarkdownEngine/renderRecognizingMath(_:)`` returns ``MarkdownMathDocument``
with ordered ``MarkdownMathPart`` values. HTML pieces form a document stream;
the caller renders each ``MarkdownMathOccurrence`` separately after this call
returns. SwiftGFM does not invoke KaTeX or trust its output.

```swift
let document = try MarkdownEngine().renderRecognizingMath("A $x^2$ example.\n")
for part in document.parts {
    switch part {
    case .html(let html): print(html)
    case .math(let formula): print(formula.literal, formula.displayMode)
    }
}
```

Inline math requires single dollars on one line; its content cannot start or
end with ASCII whitespace. Display math uses separate `$$` lines, or a
standalone `$$x$$` line.
An unescaped backtick stops the search for a closing dollar. Escaped
delimiters, invalid or missing closers, and currency-like input follow
the rules in the repository's mathematics guide.

Code, raw HTML tokens and image descriptions do not recognize math.
``MarkdownMathOccurrence/literal`` retains TeX spelling, including backslashes
and entities. For multiline display blocks it retains original line endings
but omits Markdown container prefixes. ``MarkdownMathOccurrence/source``
includes delimiters for a readable, HTML-escaped fallback. Raw HTML passthrough
is rejected by this profile. Neither the result nor inserted renderer output is
automatically sanitized. See <doc:ConcurrencyAndSecurity>.

## Typed AST

``MarkdownEngine/parseRecognizingMath(_:)`` (1.2.0 and later) returns the
math-aware ``MarkdownDocument`` without rendering HTML. Switch on
``MarkdownNode/semanticKind`` for ``MarkdownSemanticKind``, or inspect
``MarkdownNode/math`` for the formula payload. Standard node kinds are unchanged
and formula nodes are leaves. With ``MarkdownOptions/sourcePositions``, formulas
from the document source carry an exact ``MarkdownNode/byteRange``. Both
recognition paths share delimiter and error rules. Input and AST projection
limits apply to this parse.

## Table cells

By default (``MarkdownTableMathPolicy/excluded``) table cells do not recognize
math, and ``MarkdownMathDocument/containsTablesWithoutMath`` reports that a
table was present. Pass ``MarkdownTableMathPolicy/decodedCellContent`` to
recognize inline math in the cell text after the backend has split cells: an
unescaped `|` is still a cell delimiter and `\|` becomes a literal `|` in the
formula. Display math is not recognized in cells. Such formulas report
``MarkdownMathOrigin/decodedTableCell`` and have no byte range.

## Errors and recovery

With the default ``MarkdownMathRecovery/strict`` policy an unclosed display
block throws ``MarkdownMathError/unclosedDisplay`` and NUL input throws
``MarkdownMathError/nulInSource``; callers can render the original document
with ``MarkdownEngine/render(_:as:)`` instead.

Editors that display half-typed documents pass
``MarkdownMathRecovery/perFormula`` (1.3.0 and later). An unclosed opener line
is then read as ordinary Markdown, every other formula is still recognized,
and ``MarkdownDocument/mathDiagnostics`` lists ``MarkdownMathDiagnostic``
values in document order. Recovery runs at most five backend parses.
