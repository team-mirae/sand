// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "sand",
    platforms: [.macOS(.v15)],
    products: [
        .library(name: "sand", targets: ["sand"]),
        .executable(name: "sandbox", targets: ["sandbox"]),
    ],
    targets: [
        .target(name: "sand"),
        .executableTarget(name: "sandbox", dependencies: ["sand"]),
        .testTarget(name: "sandTests", dependencies: ["sand"]),
        .testTarget(name: "sandboxTests", dependencies: ["sandbox"]),
    ]
)
