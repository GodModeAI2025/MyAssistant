// swift-tools-version: 5.9
import PackageDescription

// Text-only distribution of the official 7.0.0 UniFFI bindings.
// No compiler plug-ins, tools, downloads or SwiftSyntax dependency.
let package = Package(
    name: "NobodyWho",
    platforms: [.iOS("18.5"), .watchOS(.v10)],
    products: [.library(name: "NobodyWho", targets: ["NobodyWho"])],
    targets: [
        // The FFI headers are identical for iOS, watchOS and their simulators. The app
        // selects the library per SDK and CPU in project.yml, never on arm64_32.
        .systemLibrary(name: "nobodywhoFFI", path: "NobodyWhoNative.xcframework/watchos-arm64/Headers"),
        .target(
            name: "NobodyWho",
            dependencies: ["nobodywhoFFI"],
            path: "generated",
            sources: ["nobodywho.swift"],
            linkerSettings: [.linkedFramework("Accelerate"), .linkedLibrary("c++")]
        )
    ]
)
