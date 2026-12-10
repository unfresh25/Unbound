// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Unbound",
    platforms: [.macOS(.v15)],
    products: [
        .library(name: "UnboundCore", targets: ["UnboundCore"]),
        .executable(name: "unbound", targets: ["unbound"]),
    ],
    dependencies: [
        .package(url: "https://github.com/apple/swift-argument-parser", from: "1.5.0"),
    ],
    targets: [
        .target(name: "UnboundCore"),
        .executableTarget(
            name: "unbound",
            dependencies: [
                "UnboundCore",
                .product(name: "ArgumentParser", package: "swift-argument-parser"),
            ]
        ),
        .testTarget(
            name: "UnboundCoreTests",
            dependencies: ["UnboundCore"],
            resources: [.copy("Fixtures")]
        ),
    ],
    swiftLanguageModes: [.v6]
)
