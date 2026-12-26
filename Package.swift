// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "ChatDock",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "ChatKit"),
        .executableTarget(name: "ChatDock", dependencies: ["ChatKit"]),
        .testTarget(name: "ChatKitTests", dependencies: ["ChatKit"]),
    ]
)
