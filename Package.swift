// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "BubstackAudio",
    platforms: [.macOS(.v14), .iOS(.v17)],
    products: [
        .library(name: "BubstackAudio", targets: ["BubstackAudio"])
    ],
    targets: [
        .target(name: "BubstackAudio"),
        .testTarget(name: "BubstackAudioTests", dependencies: ["BubstackAudio"])
    ]
)
