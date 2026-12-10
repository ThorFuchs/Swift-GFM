# Benchmarks

`Benchmarks/` is a separate Swift package, so the root package keeps one
library and one executable. It parses deterministic synthetic corpora at
100 KB, 1 MB and 2 MiB in five shapes (prose, tables, math, code, mixed with
alerts and footnotes) and reports the first (cold) run and the median of the
remaining (warm) runs in milliseconds.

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
| prose | 100 KB | 6.1 / 5.0 | 10.9 / 8.1 | 8.7 / 8.3 | 5.7 / 5.3 |
| prose | 1 MB | 58.6 / 43.9 | 105.4 / 73.6 | 96.3 / 96.0 | 61.8 / 61.0 |
| prose | 2 MiB | 103.9 / 95.0 | 229.0 / 203.2 | 226.3 / 237.1 | 151.5 / 141.5 |
| tables | 100 KB | 15.2 / 11.2 | 27.6 / 19.8 | 25.6 / 23.1 | 17.8 / 18.1 |
| tables | 1 MB | 170.9 / 155.9 | 340.5 / 324.1 | 376.2 / 359.8 | 237.9 / 214.3 |
| tables | 2 MiB | 364.7 / 358.7 | 641.4 / 639.9 | 847.0 / 805.4 | 525.3 / 461.2 |
| math | 100 KB | 3.3 / 3.0 | 7.5 / 4.5 | 6.1 / 5.8 | 8.4 / 9.5 |
| math | 1 MB | 52.6 / 41.5 | 72.2 / 55.9 | 71.9 / 68.8 | 82.0 / 77.3 |
| math | 2 MiB | 90.1 / 96.9 | 159.4 / 175.6 | 187.7 / 213.9 | 225.6 / 227.2 |
| code | 100 KB | 0.9 / 0.9 | 1.2 / 1.2 | 1.7 / 1.7 | 1.5 / 1.4 |
| code | 1 MB | 11.5 / 10.7 | 17.7 / 15.4 | 20.4 / 20.7 | 18.7 / 19.0 |
| code | 2 MiB | 24.5 / 22.8 | 31.1 / 35.1 | 51.0 / 50.9 | 44.3 / 44.8 |
| mixed | 100 KB | 7.1 / 8.3 | 11.2 / 12.3 | 12.0 / 12.5 | 9.8 / 9.9 |
| mixed | 1 MB | 73.2 / 64.5 | 118.6 / 116.6 | 158.9 / 203.5 | 120.1 / 131.0 |
| mixed | 2 MiB | 162.9 / 156.2 | 327.5 / 374.1 | 437.3 / 422.3 | 294.6 / 278.1 |

Observations:

- The Swift tree copy roughly doubles cmark's own cost on prose and tables;
  byte ranges and math add little on top.
- A 100 KB document parses with the full profile in about 6–25 ms here, so a
  full reparse per edit fits an interactive budget only for documents of that
  order. Larger documents need debouncing or the range-restricted reparse
  planned for 1.x.
- Table-heavy input is the slowest shape: cmark creates one node per cell.

Allocation counts are not reported; on macOS, run the benchmark under
Instruments (Allocations) for them.
