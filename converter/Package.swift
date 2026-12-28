// swift-tools-version:5.9
import PackageDescription
let package = Package(
    name: "converter",
    platforms: [.macOS(.v14)],
    targets: [.executableTarget(name: "converter", path: "Sources/converter")]
)
