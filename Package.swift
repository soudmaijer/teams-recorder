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
        .target(name: "ObjCExceptions"),
        .executableTarget(
            name: "TeamsRecorder",
            dependencies: ["TeamsRecorderCore", "ObjCExceptions", .product(name: "FluidAudio", package: "FluidAudio")]
        ),
        .testTarget(
            name: "TeamsRecorderCoreTests",
            dependencies: ["TeamsRecorderCore", "ObjCExceptions"]
        ),
    ],
    swiftLanguageModes: [.v5]
)
