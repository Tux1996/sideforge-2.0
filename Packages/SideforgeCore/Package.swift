// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "SideforgeCore",
    platforms: [
        .iOS(.v17),
        .macOS(.v14),
    ],
    products: [
        .library(name: "SideforgeCore", targets: ["SideforgeCore"])
    ],
    targets: [
        .target(
            name: "SideforgeCore",
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .testTarget(
            name: "SideforgeCoreTests",
            dependencies: ["SideforgeCore"],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
    ]
)
