// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "DouTVCore",
    platforms: [
        .macOS(.v13),
        .tvOS(.v18),
        .iOS(.v18)
    ],
    products: [
        .library(name: "DouTVCore", targets: ["DouTVCore"])
    ],
    targets: [
        .target(name: "DouTVCore"),
        .testTarget(name: "DouTVCoreTests", dependencies: ["DouTVCore"])
    ],
    swiftLanguageModes: [.v5]
)
