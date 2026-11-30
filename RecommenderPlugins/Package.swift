// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "RecommenderPlugins",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "RecommenderPlugins", targets: ["RecommenderPlugins"]),
    ],
    dependencies: [
        .package(path: "../QuickdressCore"),
    ],
    targets: [
        .target(
            name: "RecommenderPlugins",
            dependencies: [.product(name: "QuickdressCore", package: "QuickdressCore")]
        ),
        .testTarget(
            name: "RecommenderPluginsTests",
            dependencies: ["RecommenderPlugins", .product(name: "QuickdressCore", package: "QuickdressCore")]
        ),
    ]
)
