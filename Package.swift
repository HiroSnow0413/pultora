// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Pultora",
    platforms: [.macOS(.v15)],
    targets: [
        .executableTarget(name: "Pultora", path: "Sources/Pultora"),
        .testTarget(name: "PultoraTests", dependencies: ["Pultora"]),
    ]
)
