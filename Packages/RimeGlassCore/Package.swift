// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "RimeGlassCore",
    platforms: [
        .macOS(.v15)
    ],
    products: [
        .library(
            name: "RimeGlassCore",
            targets: ["RimeGlassCore"]
        )
    ],
    targets: [
        .target(
            name: "RimeGlassCore"
        ),
        .testTarget(
            name: "RimeGlassCoreTests",
            dependencies: ["RimeGlassCore"]
        )
    ]
)
