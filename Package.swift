// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "MacCleanup",
    defaultLocalization: "en",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "MacCleanup", targets: ["MacCleanup"])
    ],
    targets: [
        .executableTarget(
            name: "MacCleanup",
            path: "Sources/MacCleanup",
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ]
        ),
        .testTarget(
            name: "MacCleanupTests",
            dependencies: ["MacCleanup"],
            path: "Tests/MacCleanupTests",
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ]
        )
    ]
)
