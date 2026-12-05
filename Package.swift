// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "TeamsRecorder",
    platforms: [.macOS(.v15)],
    targets: [
        .target(name: "TeamsRecorderCore"),
        .executableTarget(
            name: "TeamsRecorder",
            dependencies: ["TeamsRecorderCore"]
        ),
        .testTarget(
            name: "TeamsRecorderCoreTests",
            dependencies: ["TeamsRecorderCore"]
        ),
    ],
    swiftLanguageModes: [.v5]
)
