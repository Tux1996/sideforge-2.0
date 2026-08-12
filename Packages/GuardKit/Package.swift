// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "GuardKit",
    platforms: [
        .iOS(.v17),
        .macOS(.v14),
    ],
    products: [
        .library(name: "GuardKit", targets: ["GuardKit"])
    ],
    dependencies: [
        .package(path: "../SideforgeCore")
    ],
    targets: [
        .target(
            name: "GuardKit",
            dependencies: ["SideforgeCore"],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .testTarget(
            name: "GuardKitTests",
            dependencies: ["GuardKit", "SideforgeCore"],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
    ]
)
