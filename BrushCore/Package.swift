// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "BrushCore",
    platforms: [
        .iOS(.v17),
        .macOS(.v14),
    ],
    products: [
        .library(name: "BrushCore", targets: ["BrushCore"]),
    ],
    targets: [
        .target(
            name: "BrushCore",
            path: "Sources/BrushCore"
        ),
        .testTarget(
            name: "BrushCoreTests",
            dependencies: ["BrushCore"],
            path: "Tests/BrushCoreTests"
        ),
    ]
)
