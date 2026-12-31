// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Talkeo",
    platforms: [.macOS(.v14)],
    targets: [
        .binaryTarget(name: "CTinyASR", path: "Vendor/CTinyASR.xcframework"),
        .target(name: "TalkeoCore", dependencies: ["CTinyASR"]),
        .executableTarget(name: "Talkeo", dependencies: ["TalkeoCore"]),
        .testTarget(name: "TalkeoCoreTests", dependencies: ["TalkeoCore"], resources: [.copy("Fixtures")]),
        .testTarget(name: "TalkeoTests", dependencies: ["Talkeo"]),
    ]
)
