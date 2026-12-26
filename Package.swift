// swift-tools-version:5.9
// Good Side. © 2026 Karat. All rights reserved. See LICENSE.md.

import PackageDescription

// For editing in Xcode or another editor. The app itself is built by Scripts/build.sh, which works
// with the Command Line Tools alone.
let package = Package(
    name: "GoodSide",
    platforms: [.macOS("14.2")],
    products: [
        .executable(name: "GoodSide", targets: ["GoodSide"]),
    ],
    targets: [
        .executableTarget(
            name: "GoodSide",
            path: "Sources/GoodSide"
        ),
    ]
)
