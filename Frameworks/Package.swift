// swift-tools-version: 5.9
//
// The engine library as a Swift package.
//
// The app's target links this package, and the package is ChiakiKit.xcframework:
// chiaki-ng built for iOS by Scripts/build-engine.sh (or by the GitHub Actions
// job in .github/workflows/build-engine.yml, which keeps the result here). The
// target has no framework to name by hand, so Streaming/ChiakiEngine.swift
// compiles against the engine as soon as the xcframework is beside this file.
//
// Without the xcframework the package cannot resolve, so a build made before the
// library exists has to run Scripts/build-engine.sh first.

import PackageDescription

let package = Package(
    name: "ChiakiKit",
    products: [
        .library(name: "ChiakiKit", targets: ["ChiakiKit"])
    ],
    targets: [
        .binaryTarget(name: "ChiakiKit", path: "ChiakiKit.xcframework")
    ]
)
