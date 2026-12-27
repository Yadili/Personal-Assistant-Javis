// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "steer",
    platforms: [.macOS(.v14)],
    dependencies: [
        .package(url: "https://github.com/apple/swift-argument-parser", from: "1.8.2"),
    ],
    targets: [
        .executableTarget(
            name: "steer",
            dependencies: [
                .product(name: "ArgumentParser", package: "swift-argument-parser"),
            ],
            path: "Sources/steer"
        ),
        .testTarget(name: "SteerTests", dependencies: ["steer"]),
    ]
)
