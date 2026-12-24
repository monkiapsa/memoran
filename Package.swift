// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "Memoran",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "Memoran", path: "Sources/Memoran")
    ]
)
