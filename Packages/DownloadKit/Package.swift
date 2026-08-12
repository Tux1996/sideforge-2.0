// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "DownloadKit",
    platforms: [
        .iOS(.v17),
        .macOS(.v14),
    ],
    products: [
        .library(name: "DownloadKit", targets: ["DownloadKit"])
    ],
    dependencies: [
        .package(path: "../SideforgeCore")
    ],
    targets: [
        .target(
            name: "DownloadKit",
            dependencies: ["SideforgeCore"],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .testTarget(
            name: "DownloadKitTests",
            dependencies: ["DownloadKit"],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
    ]
)
