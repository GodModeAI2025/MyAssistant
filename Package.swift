// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "LumiCore",
    platforms: [.macOS(.v14), .watchOS(.v11)],
    targets: [
        .target(name: "LumiCore", path: "Core"),
        .target(name: "LumiTransport", path: "Shared", exclude: ["AnimationGallery.swift", "ModelProgress.swift"]),
        .testTarget(name: "LumiTests", dependencies: ["LumiCore", "LumiTransport"], path: "Tests")
    ]
)
