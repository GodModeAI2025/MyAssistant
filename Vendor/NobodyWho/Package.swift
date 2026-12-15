// swift-tools-version: 5.9
import PackageDescription

// Watch-only distribution of the official 7.0.0 UniFFI bindings.
// No compiler plug-ins, tools, downloads or SwiftSyntax dependency.
let package = Package(
    name: "NobodyWho",
    platforms: [.watchOS(.v10)],
    products: [.library(name: "NobodyWho", targets: ["NobodyWho"])],
    targets: [
        // The FFI declarations are identical for watchOS and its simulator. The app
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
