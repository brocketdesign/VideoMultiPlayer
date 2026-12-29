// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "VideoMultiPlayer",
    platforms: [
        .macOS(.v14)
    ],
    targets: [
        // Shared logic that must be usable outside the app (the local HTTP
        // server and the web player page it serves).
        .target(
            name: "VideoMultiPlayerCore",
            path: "Sources/VideoMultiPlayerCore"
        ),
        .executableTarget(
            name: "VideoMultiPlayer",
            dependencies: ["VideoMultiPlayerCore"],
            path: "Sources/VideoMultiPlayer"
        ),
        // Runnable test suite: `swift run VideoServerTestHarness`.
        // (swift test is unavailable here — the Command Line Tools toolchain
        // ships neither XCTest nor an importable swift-testing.)
        .executableTarget(
            name: "VideoServerTestHarness",
            dependencies: ["VideoMultiPlayerCore"],
            path: "Tests/VideoServerTestHarness"
        )
    ]
)
