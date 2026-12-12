// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "PrismWheel",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "PrismWheelCore",
            targets: ["PrismWheelCore"]
        ),
        .executable(
            name: "PrismWheelApp",
            targets: ["PrismWheelApp"]
        )
    ],
    targets: [
        .target(
            name: "PrismWheelCore",
            path: "Sources/PrismWheelCore",
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ]
        ),
        .executableTarget(
            name: "PrismWheelApp",
            dependencies: ["PrismWheelCore"],
            path: "Sources/PrismWheelApp",
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ]
        ),
        .testTarget(
            name: "PrismWheelCoreTests",
            dependencies: ["PrismWheelCore"],
            path: "Tests/PrismWheelCoreTests",
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ]
        )
    ]
)
