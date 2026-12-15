// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Cue",
    platforms: [.macOS(.v26)],
    products: [
        .executable(name: "Cue", targets: ["Cue"]),
        .executable(name: "cue-check", targets: ["CueCheck"])
    ],
    targets: [
        .target(name: "CueCore"),
        .executableTarget(name: "Cue", dependencies: ["CueCore"]),
        .executableTarget(name: "CueCheck", dependencies: ["CueCore"]),
        .testTarget(name: "CueCoreTests", dependencies: ["CueCore"])
    ],
    swiftLanguageModes: [.v5]
)
