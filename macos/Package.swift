// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "Quartzo",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "Quartzo", path: "Sources/Quartzo")
    ]
)
