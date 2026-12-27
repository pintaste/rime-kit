// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "RimeKit",
    platforms: [
        .macOS(.v14),
    ],
    products: [
        .library(
            name: "RimeKitCore",
            targets: ["RimeKitCore"]
        ),
        .executable(
            name: "RimeKitApp",
            targets: ["RimeKitApp"]
        ),
    ],
    targets: [
        .target(
            name: "RimeKitCore"
        ),
        .executableTarget(
            name: "RimeKitApp",
            dependencies: ["RimeKitCore"]
        ),
        .testTarget(
            name: "RimeKitCoreTests",
            dependencies: ["RimeKitCore"]
        ),
    ]
)
