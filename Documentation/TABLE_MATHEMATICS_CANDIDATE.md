# Opt-in math in GFM table cells — RED contract

Base: the exact typed AST producer candidate
a0bb812c82225fe2e2d08c3bc2927e1b9f8f7d9b. The existing public math
profiles deliberately exclude table cells. Keep them unchanged by
default. SwiftUI-MD owner requires native inline formulas in cells.

The vendored table extension splits cells and unescapes pipes before
inline recognition (table.c unescape_pipes). Do not modify upstream
src/extensions files, infer cell ranges from backend columns, reparse
Markdown or blindly claim raw spelling fidelity. Introduce an additive,
explicit decodedCellContent policy for both typed AST and HTML stream.
The complete original document source remains authoritative. Formula
literal/source in an opted-in table cell refer to the decoded cell
stream, not a byte-exact source slice. Expose that distinction with
MarkdownMathOrigin.decodedTableCell; outside cells preserve existing
documentSource capture. The selected policy belongs to document/profile
identity. containsTablesWithoutMath remains an exclusion-profile
indicator, not a formula presence predicate.

GFM splitting takes precedence: an escaped pipe decoded by the backend
is a literal pipe in the cell TeX, unescaped pipe is a column delimiter.
No display blocks in cells. Preserve inline math delimiters and existing
code/image-description/link-destination exclusions, errors, resource
limits and ordinary render/parse byte parity. Use the existing parser
extension and lock; no vendor source change. Prove custom typed inline
node acceptance in actual cells and exact AST/HTML stream ordering,
including fallback for unsupported shapes. Do not equate decoded spelling
with an editable byte range. Future source-origin maps are separate.

Two RED tests compile against additive API scaffolding and require
actual typed cell math, origin/profile provenance, escaped-pipe handling,
AST/HTML parity and ordinary/default conservation. The new overloads
currently delegate to the old excluded profile, intentionally failing.
No implementation or producer qualification yet. No repin, merge or
release. Follow CONTRIBUTING.md including swift format, DocC, actual
independent backend parity and platform matrix. GREEN implementation
belongs only in SwiftGFM's own optional bridge and Swift wrapper.
