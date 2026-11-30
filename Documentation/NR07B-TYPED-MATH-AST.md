# NR07B.1 — typed math producer contract

Owner authorized NR07B after local SwiftUI-MD NR07A qualification at
`af6d26ffcfb24106b4dbf657100635c68681f697`. SwiftGFM baseline main
`0341c724cade0a907627def54e95ddb3745b070a`, pinned backend unchanged. Candidate only; no release or consumer
repin authorized by this implementation.

- Reuse the existing opt-in C math extension and its delimiter/validation
  behavior. In the bridge, collect the node-owned formula data in the existing
  preorder validation pass. HTML projection still installs its nonce markers;
  AST projection does not. A context-local occurrence index is checked against
  the collected item identity before copying. All C operations under the
  existing lock. No upstream src/extensions edits, new dependency or HTML parse.
- Add a typed semantic view rather than new cases in the existing public
  MarkdownNodeKind enum (major under the repository's policy).
  MarkdownSemanticKind has markdown, inlineMath and displayMath; formula
  payload is the same MarkdownMathOccurrence contract as the HTML stream.
  Legacy custom kinds for recognized nodes retain inert source, not sentinels.
  Default parse/render are unchanged. Opt-in document flag distinguishes
  recognition profile for consumers; no configuration/cache inference.
- Preserve original source, raw backend coordinates, and captured UTF-8;
  no invented editable ranges or unsupported math in code/table/image contexts.
  Explicit failure on existing math profile errors, no silent fallback.
- Eight new public-API test methods: typed leaves, differential recognition
  and bytes, ordinary opt-in compatibility, container/reference structure,
  error/limit parity, retained node lifetime and hashing, occurrence/footnote
  order, concurrent ordinary/HTML/AST calls. Existing tests unchanged.
- Qualification: exact source, debug/release Swift tests, strict format,
  backend/fixture integrity, independent cmark comparison, documentation,
  sanitizer and supported platform checks per CONTRIBUTING.md. Report actual
  results, do not infer them from authored tests.
- NR07B.2 consumer work begins after producer candidate qualification and
  explicit release/pin decision. SwiftUI-MD must add typed IR math cases,
  parse-mode cache identity, provider binding and native end-to-end witnesses.
  No automatic dollar-math claims before those gates.

Status: NOT_RUN.
