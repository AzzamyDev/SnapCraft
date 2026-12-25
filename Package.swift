// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "SnapCraft",
    platforms: [.macOS(.v15)],
    targets: [
        .target(name: "SnapCore"),
        .target(name: "COnnx"),
        .executableTarget(name: "SnapCraft", dependencies: ["SnapCore", "COnnx"]),
        .testTarget(name: "SnapCoreTests", dependencies: ["SnapCore"])
    ]
)
