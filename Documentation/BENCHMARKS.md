# Benchmarks

`Benchmarks/` is a separate Swift package, so the root package keeps one
library and one executable. It parses deterministic synthetic corpora at
100 KB, 1 MB and 2 MiB in five shapes (prose, tables, math, code, mixed with
alerts and footnotes) and two adversarial math shapes (dense, broken), and
reports the first (cold) run and the median of the remaining (warm) runs in
milliseconds.

```bash
swift run -c release --package-path Benchmarks
```

Set `SWIFTGFM_BENCH_ITERATIONS` to change the number of runs (default 7).

Columns:

- **render html:** `MarkdownEngine.render(_:)` with `.gfm` — cmark parse plus
  HTML rendering, the cmark-only baseline.
- **parse ast:** `parse(_:)` with `.gfm` — cmark parse plus the copy into the
  Swift-owned tree.
- **viewMarkdownV1:** `MarkdownParseProfile.viewMarkdownV1.parse(_:)` — source
  positions, byte ranges, footnotes, math with table cells and recovery, alerts.
- **math html stream:** `renderRecognizingMath` with table cells and recovery.

## Baseline (2026-12-10)

Linux x86_64 container, 4 cores, Swift 6.4.3, release build, 7 iterations.
These are not Apple-silicon numbers; use them to compare revisions on the
same machine, not as product budgets.

| corpus | size | render html | parse ast | viewMarkdownV1 | math html stream |
| --- | --- | ---: | ---: | ---: | ---: |
| prose | 100 KB | 5.1 / 5.1 | 9.8 / 8.1 | 9.2 / 8.5 | 6.2 / 5.6 |
| prose | 1 MB | 56.5 / 40.6 | 101.0 / 79.4 | 115.4 / 102.3 | 61.9 / 65.5 |
| prose | 2 MiB | 90.2 / 92.5 | 186.8 / 213.6 | 283.7 / 268.9 | 166.7 / 157.8 |
| tables | 100 KB | 11.5 / 11.4 | 21.7 / 21.2 | 26.1 / 28.6 | 22.3 / 21.6 |
| tables | 1 MB | 183.4 / 143.1 | 311.2 / 305.6 | 413.8 / 418.0 | 299.9 / 286.0 |
| tables | 2 MiB | 396.3 / 378.0 | 706.3 / 661.5 | 807.0 / 873.1 | 551.3 / 481.7 |
| math | 100 KB | 3.2 / 3.0 | 7.9 / 4.8 | 5.9 / 6.1 | 8.3 / 8.0 |
| math | 1 MB | 39.5 / 33.6 | 52.8 / 53.2 | 79.0 / 72.8 | 82.3 / 77.3 |
| math | 2 MiB | 77.8 / 76.0 | 125.3 / 126.8 | 187.0 / 183.5 | 215.5 / 213.9 |
| code | 100 KB | 1.5 / 1.1 | 1.7 / 1.7 | 2.1 / 2.2 | 1.9 / 1.8 |
| code | 1 MB | 13.3 / 13.0 | 18.5 / 17.5 | 25.2 / 25.1 | 19.0 / 18.0 |
| code | 2 MiB | 22.3 / 20.6 | 31.2 / 30.9 | 42.2 / 42.5 | 45.7 / 46.1 |
| mixed | 100 KB | 6.2 / 6.0 | 11.2 / 11.0 | 15.4 / 13.9 | 10.1 / 10.7 |
| mixed | 1 MB | 71.7 / 65.7 | 147.2 / 126.5 | 165.3 / 164.5 | 93.5 / 98.2 |
| mixed | 2 MiB | 154.8 / 162.8 | 301.0 / 329.1 | 377.8 / 415.7 | 317.5 / 261.4 |
| dense | 100 KB | 2.0 / 1.3 | 1.4 / 1.5 | 8.1 / 7.5 | 10.9 / 10.9 |
| dense | 1 MB | 25.3 / 22.1 | 19.7 / 19.0 | 96.5 / 96.9 | 115.0 / 114.5 |
| dense | 2 MiB | 38.0 / 33.6 | 32.1 / 34.4 | 200.9 / 217.8 | 296.5 / 297.4 |
| broken | 100 KB | 3.8 / 3.1 | 5.1 / 4.8 | 5.0 / 4.9 | 8.2 / 6.2 |
| broken | 1 MB | 43.3 / 35.0 | 53.5 / 45.8 | 82.9 / 84.8 | 88.3 / 92.9 |
| broken | 2 MiB | 106.0 / 69.2 | 125.8 / 151.1 | 205.9 / 197.0 | 227.9 / 227.0 |

Observations:

- The Swift tree copy roughly doubles cmark's own cost on prose and tables;
  byte ranges, alerts and math add up to about another third on top.
- A 100 KB document parses with the full profile in about 2–29 ms here, so a
  full reparse per edit fits an interactive budget only for documents of that
  order. Hosts should debounce reparsing of larger documents.
- Table-heavy input is the slowest shape: cmark creates one node per cell.
- All shapes scale linearly with size. The two adversarial corpora check this:
  `dense` puts every formula of the document into one paragraph, and `broken`
  inserts an unclosed `$$` opener every 50 blocks, which exercises per-formula
  recovery.

Allocation counts are not reported; on macOS, run the benchmark under
Instruments (Allocations) for them.
