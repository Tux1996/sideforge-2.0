// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "SideforgeUI",
    platforms: [
        .iOS(.v17)
    ],
    products: [
        .library(name: "SideforgeUI", targets: ["SideforgeUI"])
    ],
    dependencies: [
        .package(path: "../SideforgeCore"),
        .package(path: "../VaultKit"),
        .package(path: "../GuardKit"),
        .package(path: "../SigningKit"),
        .package(path: "../InstallKit"),
        .package(path: "../DownloadKit"),
        .package(path: "../CatalogKit"),
    ],
    targets: [
        .target(
            name: "SideforgeUI",
            dependencies: [
                "SideforgeCore",
                "VaultKit",
                "GuardKit",
                "SigningKit",
                "InstallKit",
                "DownloadKit",
                "CatalogKit",
            ],
            swiftSettings: [.swiftLanguageMode(.v6)]
        )
    ]
)
