// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "KeyMan",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "KeyManCore", targets: ["KeyManCore"]),
        .executable(name: "KeyManCLI", targets: ["KeyManCLI"]),
    ],
    dependencies: [
        // swift-crypto exposes the CryptoKit API on Linux; on Apple platforms
        // it simply re-exports the system CryptoKit.
        .package(url: "https://github.com/apple/swift-crypto.git", from: "3.0.0"),
    ],
    targets: [
        .target(
            name: "KeyManCore",
            dependencies: [
                .product(name: "Crypto", package: "swift-crypto"),
            ],
            path: "Sources/KeyManCore"
        ),
        // The GUI app is Apple-only; Linux builds use KeyManCLI.
        .executableTarget(
            name: "KeyManApp",
            dependencies: ["KeyManCore"],
            path: "Sources/KeyMan"
        ),
        .executableTarget(
            name: "KeyManCLI",
            dependencies: ["KeyManCore"],
            path: "Sources/KeyManCLI"
        ),
        .executableTarget(
            name: "KeyManTests",
            dependencies: ["KeyManCore"],
            path: "Tests"
        ),
    ]
)
