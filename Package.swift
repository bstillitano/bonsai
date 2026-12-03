// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "Bonsai",
    platforms: [.macOS(.v15)],
    targets: [
        .executableTarget(name: "Bonsai", path: "Sources/Bonsai", swiftSettings: [.swiftLanguageMode(.v5)])
    ]
)
