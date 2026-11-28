// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "MiaoU",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "MiaoU", targets: ["MiaoUApp"])
    ],
    targets: [
        .executableTarget(
            name: "MiaoUApp",
            path: "Sources/MiaoUApp"
        ),
        .testTarget(
            name: "MiaoUAppTests",
            dependencies: ["MiaoUApp"],
            path: "Tests/MiaoUAppTests"
        )
    ],
    swiftLanguageModes: [.v5]
)
