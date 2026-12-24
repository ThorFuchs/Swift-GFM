# Changelog

All notable changes to this project are documented here. The project follows
[Semantic Versioning](https://semver.org); see the
[versioning policy](README.md#versioning-and-api-stability).

## Unreleased

## 1.4.0

- Add heading IDs: `MarkdownHeadingIDStyle` (`.github` and
  `.commonMarkGhPages`) and `MarkdownHeadingIDGenerator`, which adds `-1`,
  `-2` suffixes per document. Pure functions over heading text or inner HTML,
  checked against jekyll-commonmark-ghpages 0.5.1 and github-slugger 2.0.0. Additive; rendered
  output is unchanged.

## 1.3.0

- Add exact UTF-8 block byte ranges: `MarkdownNode.byteRange`,
  `MarkdownByteRange`, `MarkdownDocument.lineIndex`, `MarkdownDocument.bytes(in:)`,
  `MarkdownLineIndex` and `MarkdownNodeKind.isBlock`. Available with
  `.sourcePositions`; trailing blank lines are excluded. Additive; existing
  `range` coordinates are unchanged.
- Math AST nodes carry byte ranges too: display formulas cover both fences,
  inline formulas their verified `$…$` spelling; decoded table-cell formulas
  have none.
- Add per-formula math recovery: `MarkdownMathRecovery` (`.strict`,
  `.perFormula`), `MarkdownMathDiagnostic` and `mathDiagnostics` on
  `MarkdownDocument` and `MarkdownMathDocument`, through new
  `parseRecognizingMath(_:tableCells:recovery:)` and
  `renderRecognizingMath(_:tableCells:recovery:)` overloads. An unclosed `$$`
  or a NUL byte no longer has to fail the whole document; formulas before a
  long chain of unclosed openers are kept. Existing calls keep the strict
  behaviour.
- Recognize GitHub alerts on top-level block quotes: `MarkdownNode.alert`,
  `MarkdownAlert` and `MarkdownAlert.Kind`. Node kinds are unchanged.
- Add `MarkdownParseProfile` with `viewMarkdownV1`, `parse(_:)` and a stable
  `identity` for cache keys.
- Add a release-build benchmark package (`Benchmarks/`) and a recorded
  baseline in `Documentation/BENCHMARKS.md`.
- Node equality and hashing now include `byteRange` and `alert`.
- Fix: a display math block's source range now ends on its closing `$$` line
  instead of the line before it.
- Fix: a list containing display math is no longer rendered and parsed as a
  loose list when no blank line separates its items. cmark treated the rest of
  each formula's line as blank; formulas now get the exemption that fenced code
  has.
- The API additions are additive relative to 1.2.0. The tools requirement
  (Swift 6.4) and the vendored parser pin are unchanged.

## 1.2.0

- Add opt-in typed mathematics to the AST via
  `MarkdownEngine.parseRecognizingMath(_:)`, `MarkdownNode.semanticKind`
  and `MarkdownNode.math`. Existing `MarkdownNodeKind` cases and the ordinary
  parse/render defaults are unchanged.
- Add explicitly opt-in decoded GFM table-cell mathematics and captured
  spelling provenance for typed math and HTML/math streams. Existing excluded
  table-cell defaults and ordinary cmark behavior are unchanged.
- Require Swift tools 6.4 or newer (Swift 6 language mode). No OS deployment
  floor is added. This is a compiler requirement increase relative to 1.1.0.
  Consumers still on earlier compilers must retain a compatible earlier release.
- The API additions are additive relative to 1.1.0; the new math-specific enums
  were not present in the published 1.1.0 API. The vendored parser pin is unchanged.

## 1.1.0

- Add `MarkdownEngine.renderRecognizingMath(_:)`, an opt-in HTML document
  stream that carries inline and display TeX separately for a caller-provided
  renderer. It preserves the captured formula spelling without requiring
  KaTeX. The standard cmark render and parse profiles remain unchanged.
- Document the math profile's delimiter rules, safe insertion positions and
  fallback behavior. Math is not recognized in table cells, code or image
  descriptions; unsafe raw HTML and NUL input are rejected by this profile.

## 1.0.1

- Add a GFM syntax guide and a gallery of runnable Markdown examples with
  verified HTML output and styled browser previews.
- Remove two bundled test fixtures with unresolved individual provenance from
  new source snapshots, and add independently authored regression cases. The
  pinned backend and runtime behavior are unchanged.

## 1.0.0

First public release.

- Render Markdown with the vendored, unmodified GitHub cmark-gfm
  `0.29.0.gfm.13` (`27d942c8b0a62d192f616e5bf3578f4b6a89e180`) to HTML, XML,
  CommonMark, plain text, LaTeX, and man.
- Parse into a read-only, `Sendable`, `Hashable` Swift AST with typed node
  kinds, source ranges, footnotes, task lists, and table alignments, plus
  iterative visitors and walkers.
- Configure the five built-in GFM extensions and every cmark-gfm option.
  `MarkdownConfiguration()` and `MarkdownEngine()` both default to the GFM
  extensions; unsupported extension and option bits are rejected.
- Bound input size and AST size or depth with optional `MarkdownResourceLimits`.
- Report failures as `MarkdownEngineError` with an extensible `code` and
  context.
- Serialize all backend access through one lock, and rename the vendored C
  globals so SwiftGFM links next to other cmark copies.
- `swift-gfm` command line that mirrors `cmark-gfm`, including file arguments.
- Supports Swift 6.0 and later on macOS, Linux, iOS, tvOS, watchOS, visionOS,
  WebAssembly (WASI), and the Static Linux SDK.
- API reference and guides at
  https://thorfuchs.github.io/Swift-GFM/documentation/swiftgfm/.
