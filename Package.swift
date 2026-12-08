// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "macSpace",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "macspace", targets: ["macspace"])
    ],
    dependencies: [
        .package(url: "https://github.com/apple/swift-argument-parser", from: "1.5.0")
    ],
    targets: [
        .target(name: "MacSpaceCore"),
        .target(name: "MacSpaceSystem", dependencies: ["MacSpaceCore"]),
        .target(
            name: "MacSpaceCLI",
            dependencies: ["MacSpaceCore", .product(name: "ArgumentParser", package: "swift-argument-parser")]
        ),
        .target(name: "MacSpaceTestSupport", dependencies: ["MacSpaceCore"]),
        .executableTarget(name: "macspace", dependencies: ["MacSpaceCore", "MacSpaceSystem", "MacSpaceCLI"]),
        .testTarget(
            name: "MacSpaceCoreTests",
            dependencies: ["MacSpaceCore", "MacSpaceTestSupport"],
            resources: [.copy("Fixtures")]
        ),
        .testTarget(
            name: "MacSpaceCLITests",
            dependencies: ["MacSpaceCLI", "MacSpaceCore", "MacSpaceTestSupport"]
        ),
        .testTarget(
            name: "MacSpaceSystemTests",
            dependencies: ["MacSpaceSystem", "MacSpaceCore"]
        ),
    ]
)
