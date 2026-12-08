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
            dependencies: ["TeamsRecorderCore", "ObjCExceptions", .product(name: "FluidAudio", package: "FluidAudio")],
            // SwiftPM records the deployment target as the SDK version. macOS turns on Liquid Glass
            // only for apps built against SDK 26 or later, so the real SDK version is stated here.
            linkerSettings: [.unsafeFlags(["-Xlinker", "-platform_version", "-Xlinker", "macos", "-Xlinker", "15.0", "-Xlinker", "26.0"])]
        ),
        .testTarget(
            name: "TeamsRecorderCoreTests",
            dependencies: ["TeamsRecorderCore", "ObjCExceptions"]
        ),
    ],
    swiftLanguageModes: [.v5]
)
