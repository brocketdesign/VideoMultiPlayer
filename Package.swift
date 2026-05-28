// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "VideoMultiPlayer",
    platforms: [
        .macOS(.v14)
    ],
    targets: [
        .executableTarget(
            name: "VideoMultiPlayer",
            path: "Sources/VideoMultiPlayer"
        )
    ]
)
