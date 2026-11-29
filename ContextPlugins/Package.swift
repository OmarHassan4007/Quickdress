// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "ContextPlugins",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "ContextPlugins", targets: ["ContextPlugins"]),
    ],
    dependencies: [
        .package(path: "../QuickdressCore"),
    ],
    targets: [
        .target(
            name: "ContextPlugins",
            dependencies: [.product(name: "QuickdressCore", package: "QuickdressCore")]
        ),
        .testTarget(
            name: "ContextPluginsTests",
            dependencies: ["ContextPlugins", .product(name: "QuickdressCore", package: "QuickdressCore")]
        ),
    ]
)
