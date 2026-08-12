// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "SigningKit",
    platforms: [
        .iOS(.v17),
        .macOS(.v14),
    ],
    products: [
        .library(name: "SigningKit", targets: ["SigningKit"])
    ],
    dependencies: [
        .package(path: "../SideforgeCore"),
        .package(path: "../VaultKit"),
        .package(path: "../GuardKit"),
        // OpenSSL is Zsign's own dependency (Apache-2.0) — see THIRD_PARTY_NOTICES.md.
        .package(url: "https://github.com/krzyzanowskim/OpenSSL", from: "3.3.3001"),
    ],
    targets: [
        // Vendored, restructured copy of claration/Zsign-Package (pinned commit) — see
        // Vendor/Zsign/NOTICE.md for exactly what changed and why, and
        // THIRD_PARTY_NOTICES.md for the full license/provenance record.
        .target(
            name: "ZsignC",
            dependencies: [
                .product(name: "OpenSSL", package: "OpenSSL")
            ],
            path: "Vendor/Zsign/Sources/ZsignC",
            sources: [
                "archo.cpp",
                "bundle.cpp",
                "macho.cpp",
                "openssl.cpp",
                "signing.cpp",
                "utils.mm",
                "zsign.mm",
                "common/base64.cpp",
                "common/fs.cpp",
                "common/json.cpp",
                "common/log.cpp",
                "common/sha.cpp",
                "common/timer.cpp",
                "common/util.cpp",
            ],
            publicHeadersPath: "include",
            cxxSettings: [
                .headerSearchPath("."),
                .headerSearchPath("common"),
                .unsafeFlags(["-std=c++17"]),
            ],
            linkerSettings: [
                .linkedFramework("OpenSSL")
            ]
        ),
        .target(
            name: "Zsign",
            dependencies: ["ZsignC"],
            path: "Vendor/Zsign/Sources/Zsign"
        ),
        .target(
            name: "SigningKit",
            dependencies: [
                "SideforgeCore",
                "VaultKit",
                "GuardKit",
                "Zsign",
            ],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .testTarget(
            name: "SigningKitTests",
            dependencies: ["SigningKit", "SideforgeCore", "GuardKit"],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
    ]
)
