// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "InstallKit",
    platforms: [
        .iOS(.v17),
        .macOS(.v14),
    ],
    products: [
        .library(name: "InstallKit", targets: ["InstallKit"])
    ],
    dependencies: [
        .package(path: "../SideforgeCore")
    ],
    targets: [
        .target(
            name: "InstallKit",
            dependencies: ["SideforgeCore"],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .testTarget(
            name: "InstallKitTests",
            dependencies: ["InstallKit"],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
    ]
)
