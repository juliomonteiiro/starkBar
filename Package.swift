// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "StarkBar",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "StarkBar", targets: ["StarkBar"])
    ],
    targets: [
        .target(name: "StarkBarCore"),
        .executableTarget(
            name: "StarkBar",
            dependencies: ["StarkBarCore"]
        ),
        .testTarget(
            name: "StarkBarTests",
            dependencies: ["StarkBarCore"]
        )
    ],
    swiftLanguageModes: [.v6]
)
