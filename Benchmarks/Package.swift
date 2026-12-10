// swift-tools-version: 6.4
// SPDX-License-Identifier: Apache-2.0

// A separate package so the root package keeps exactly one library and one
// executable. Run with: swift run -c release --package-path Benchmarks
import PackageDescription

let package = Package(
    name: "SwiftGFMBenchmarks",
    platforms: [.macOS(.v14)],
    dependencies: [.package(name: "swift-gfm", path: "..")],
    targets: [
        .executableTarget(
            name: "swift-gfm-benchmark",
            dependencies: [.product(name: "SwiftGFM", package: "swift-gfm")]
        )
    ],
    swiftLanguageModes: [.v6]
)
