// SPDX-License-Identifier: Apache-2.0

import Foundation
import SwiftGFM

/// Deterministic corpora, so results are comparable between runs and machines.
enum Corpus: String, CaseIterable {
    case prose, tables, math, code, mixed
    /// Adversarial: thousands of inline formulas in one paragraph.
    case dense
    /// Adversarial: unclosed display openers, which trigger math recovery.
    case broken

    func block(_ n: Int) -> String {
        switch self {
        case .prose:
            return "## Section \(n)\n\nThe *quick* brown fox \(n) jumps over the **lazy** dog, with a "
                + "[link](https://example.com/\(n)) and `code \(n)`. Grüße, café, 🎉.\n"
                + "A second line continues the paragraph.\n\n- item one\n- item two with ~~strike~~\n\n"
        case .tables:
            return "| Name | Value \(n) | Note |\n| :--- | ---: | --- |\n"
                + (0..<6).map { "| row \($0) | \($0 * n) | *x* `y` |\n" }.joined() + "\n"
        case .math:
            return "Energy $E = mc^2$ and $\\alpha_{\(n)} + \\beta$ in a sentence, plus $x$.\n\n"
                + "$$\n\\int_0^{\(n)} f(x)\\,dx = \\sum_{k=1}^{n} k\n$$\n\n"
        case .code:
            return "```swift\nfunc f\(n)(x: Int) -> Int {\n    let y = x * \(n)\n    return y + 1\n}\n```\n\n"
                + "    indented \(n)\n\n"
        case .mixed:
            return [Corpus.prose, .tables, .math, .code][n % 4].block(n)
                + (n % 7 == 0 ? "> [!NOTE]\n> Alert \(n)[^\(n)]\n\n[^\(n)]: Footnote.\n\n" : "")
        case .dense:
            return "$x_{\(n)}$ and "
        case .broken:
            return n % 50 == 0 ? "$$\n\\frac{a}{\(n)}\n\n" : Corpus.math.block(n)
        }
    }

    func text(bytes: Int) -> String {
        var result = ""
        var n = 0
        while result.utf8.count < bytes {
            result += block(n)
            n += 1
        }
        return result
    }
}

func measure(_ iterations: Int, _ body: () throws -> Void) rethrows -> (cold: Double, median: Double) {
    let clock = ContinuousClock()
    var samples: [Double] = []
    for _ in 0..<iterations {
        let elapsed = try clock.measure(body)
        samples.append(Double(elapsed.components.attoseconds) / 1e15 + Double(elapsed.components.seconds) * 1e3)
    }
    let warm = samples.dropFirst().sorted()
    return (samples[0], warm.isEmpty ? samples[0] : warm[warm.count / 2])
}

let sizes = [("100 KB", 100_000), ("1 MB", 1_000_000), ("2 MiB", 2 * 1_048_576)]
let iterations = Int(ProcessInfo.processInfo.environment["SWIFTGFM_BENCH_ITERATIONS"] ?? "") ?? 7
let profile = MarkdownParseProfile.viewMarkdownV1
let plain = MarkdownEngine(configuration: .gfm)
let math = MarkdownEngine(configuration: profile.configuration)

print("profile \(profile.identity), \(iterations) iterations, times in ms (cold / warm median)")
print("corpus  size    | render html     | parse ast       | viewMarkdownV1  | math html stream")
for corpus in Corpus.allCases {
    for (label, bytes) in sizes {
        let source = corpus.text(bytes: bytes)
        let html = try measure(iterations) { _ = try plain.render(source) }
        let ast = try measure(iterations) { _ = try plain.parse(source) }
        let v1 = try measure(iterations) { _ = try profile.parse(source) }
        let stream = try measure(iterations) {
            _ = try math.renderRecognizingMath(source, tableCells: .decodedCellContent, recovery: .perFormula)
        }
        func cell(_ value: (cold: Double, median: Double)) -> String {
            String(format: "%7.1f / %6.1f", value.cold, value.median)
        }
        print(
            corpus.rawValue.padding(toLength: 7, withPad: " ", startingAt: 0) + " "
                + label.padding(toLength: 7, withPad: " ", startingAt: 0)
                + " | \(cell(html)) | \(cell(ast)) | \(cell(v1)) | \(cell(stream))")
    }
}
