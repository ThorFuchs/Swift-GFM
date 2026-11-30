# Changelog

All notable changes to this project are documented here. The project follows
[Semantic Versioning](https://semver.org); see the
[versioning policy](README.md#versioning-and-api-stability).

## Unreleased

- Candidate: add an explicit opt-in decoded GFM table-cell math policy and
  captured-spelling provenance for typed math and HTML/math streams. Keep
  existing excluded defaults and ordinary cmark behavior unchanged. Qualification pending.

- Adopt Swift tools 6.4 as the minimum development/compiler requirement for the package and AST parity probe. Keep Swift 6 language mode and do not add OS deployment floors. Existing published tags are unchanged. CI retains platform, sanitizer, parity and security gates while retiring Swift 6.0–6.3 compiler jobs. Release version decision remains open.

- Add opt-in `MarkdownEngine.parseRecognizingMath(_:)`, exposing typed math leaves
  through `MarkdownNode.semanticKind` and `math`. Both math profiles use the
  existing parser extension; no HTML round trip in the AST path. Existing
  `MarkdownNodeKind` cases, ordinary parse/render and backend pin remain unchanged.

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
