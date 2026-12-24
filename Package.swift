// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "Muistio",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "Muistio", path: "Sources/Muistio")
    ]
)
