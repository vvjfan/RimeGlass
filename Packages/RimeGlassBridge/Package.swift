// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "RimeGlassBridge",
    platforms: [
        .macOS(.v15)
    ],
    products: [
        .library(
            name: "RimeGlassBridge",
            targets: ["RimeGlassBridge"]
        )
    ],
    dependencies: [
        .package(
            url: "https://github.com/ghostflyby/librime-xcframework.git",
            exact: "1.18.0-pack.0.0.0"
        )
    ],
    targets: [
        .target(
            name: "RimeGlassBridge",
            dependencies: [
                .product(name: "Rime", package: "librime-xcframework"),
                .product(name: "RimeOpenCCData", package: "librime-xcframework")
            ]
        )
    ]
)
