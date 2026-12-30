// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "NotchGoblin",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "GoblinCore", targets: ["GoblinCore"]),
        .executable(name: "NotchGoblin", targets: ["NotchGoblin"])
    ],
    targets: [
        .target(name: "GoblinCore"),
        .executableTarget(name: "NotchGoblin", dependencies: ["GoblinCore"], resources: [.process("Resources")]),
        .testTarget(name: "GoblinCoreTests", dependencies: ["GoblinCore"])
    ]
)
