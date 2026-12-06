// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "TeamsRecorder",
    platforms: [.macOS(.v15)],
    dependencies: [
        .package(url: "https://github.com/FluidInference/FluidAudio.git", from: "0.18.5"),
    ],
    targets: [
        .target(name: "TeamsRecorderCore"),
        .executableTarget(
            name: "TeamsRecorder",
            dependencies: ["TeamsRecorderCore", .product(name: "FluidAudio", package: "FluidAudio")]
        ),
        .testTarget(
            name: "TeamsRecorderCoreTests",
            dependencies: ["TeamsRecorderCore"]
        ),
    ],
    swiftLanguageModes: [.v5]
)
