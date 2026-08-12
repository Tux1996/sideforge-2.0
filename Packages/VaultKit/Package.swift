// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "VaultKit",
    platforms: [
        .iOS(.v17),
        .macOS(.v14),
    ],
    products: [
        .library(name: "VaultKit", targets: ["VaultKit"])
    ],
    dependencies: [
        .package(path: "../SideforgeCore")
    ],
    targets: [
        .target(
            name: "VaultKit",
            dependencies: ["SideforgeCore"],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .testTarget(
            name: "VaultKitTests",
            dependencies: ["VaultKit"],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
    ]
)
