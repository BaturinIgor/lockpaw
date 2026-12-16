// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "LockpawCore",
    platforms: [.iOS(.v16), .macOS(.v13)],
    products: [.library(name: "LockpawCore", targets: ["LockpawCore"])],
    targets: [
        .target(name: "LockpawCore"),
        .testTarget(name: "LockpawCoreTests", dependencies: ["LockpawCore"]),
    ]
)
