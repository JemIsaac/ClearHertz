// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "ClearHertz",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "TuningEngine"),
        .testTarget(name: "TuningEngineTests", dependencies: ["TuningEngine"]),
    ]
)
