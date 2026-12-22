// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "CompleteType",
    platforms: [.macOS(.v14)],
    targets: [
        .binaryTarget(name: "llama", path: "Vendor/llama.xcframework"),
        .target(name: "CompleteTypeCore", dependencies: ["llama"]),
        .executableTarget(
            name: "CompleteType", dependencies: ["CompleteTypeCore"],
            linkerSettings: [.unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"])]),
        .executableTarget(name: "ct-bench", dependencies: ["CompleteTypeCore"]),
        .testTarget(name: "CoreTests", dependencies: ["CompleteTypeCore"]),
    ]
)
