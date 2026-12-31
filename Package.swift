// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "TinyFlow",
    platforms: [.macOS(.v14)],
    targets: [
        .binaryTarget(name: "CTinyASR", path: "Vendor/CTinyASR.xcframework"),
        .target(name: "TinyFlowCore", dependencies: ["CTinyASR"]),
        .executableTarget(name: "TinyFlow", dependencies: ["TinyFlowCore"]),
        .testTarget(name: "TinyFlowCoreTests", dependencies: ["TinyFlowCore"], resources: [.copy("Fixtures")]),
        .testTarget(name: "TinyFlowTests", dependencies: ["TinyFlow"]),
    ]
)
