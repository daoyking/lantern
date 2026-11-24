// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "NotchIsle",
    platforms: [
        .macOS(.v14)
    ],
    targets: [
        .executableTarget(
            name: "NotchIsle",
            path: "Sources/NotchIsle"
        ),
        .testTarget(
            name: "NotchIsleTests",
            dependencies: ["NotchIsle"],
            path: "Tests/NotchIsleTests"
        )
    ]
)
