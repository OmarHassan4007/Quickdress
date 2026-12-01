// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "FilterPlugins",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "FilterPlugins", targets: ["FilterPlugins"]),
    ],
    dependencies: [
        .package(path: "../QuickdressCore"),
    ],
    targets: [
        .target(
            name: "FilterPlugins",
            dependencies: [.product(name: "QuickdressCore", package: "QuickdressCore")]
        ),
    ]
)
