// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "DogewalletCore",
    platforms: [
        .iOS(.v16),
        .macOS(.v13),
    ],
    products: [
        .library(name: "DogewalletCore", targets: ["DogewalletCore"]),
    ],
    targets: [
        .target(
            name: "CSecp256k1",
            path: "Sources/CSecp256k1",
            sources: [
                "src/secp256k1.c",
                "src/precomputed_ecmult.c",
                "src/precomputed_ecmult_gen.c",
            ],
            publicHeadersPath: "include",
            cSettings: [
                .headerSearchPath("src"),
                .headerSearchPath("include"),
                .define("ECMULT_WINDOW_SIZE", to: "15"),
                .define("ECMULT_GEN_KB", to: "86"),
            ]
        ),
        .target(
            name: "DogewalletCore",
            dependencies: ["CSecp256k1"],
            resources: [
                .process("Resources"),
            ]
        ),
        .testTarget(
            name: "DogewalletCoreTests",
            dependencies: ["DogewalletCore"]
        ),
    ]
)
