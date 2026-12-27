// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "ClearHertz",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "TuningEngine"),
        .executableTarget(name: "ClearHertz", dependencies: ["TuningEngine"]),
        .target(name: "TestSupport", dependencies: ["TuningEngine"], path: "Tests/TestSupport"),
        .testTarget(name: "TuningEngineTests", dependencies: ["TuningEngine", "TestSupport"]),
        .testTarget(name: "ClearHertzTests", dependencies: ["ClearHertz", "TuningEngine", "TestSupport"]),
    ]
)
