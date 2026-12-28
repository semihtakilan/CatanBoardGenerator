// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "BoardCore",
    platforms: [.iOS(.v17), .macOS(.v13)],
    products: [
        .library(name: "BoardCore", targets: ["BoardCore"])
    ],
    targets: [
        // The games' guides are words, kept as files: see `Guide`.
        .target(name: "BoardCore", resources: [.process("Guides")]),
        .testTarget(
            name: "BoardCoreTests",
            dependencies: ["BoardCore"]
        )
    ]
)
