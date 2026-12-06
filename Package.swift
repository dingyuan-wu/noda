// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Noda",
    platforms: [
        .macOS(.v26)
    ],
    products: [
        .library(name: "NodaCore", targets: ["NodaCore"]),
        .executable(name: "Noda", targets: ["Noda"])
    ],
    targets: [
        .target(
            name: "NodaCore",
            path: "Sources/NodaCore"
        ),
        .executableTarget(
            name: "Noda",
            dependencies: ["NodaCore"],
            path: "Sources/Noda"
        ),
        .testTarget(
            name: "NodaCoreTests",
            dependencies: ["NodaCore"],
            path: "Tests/NodaCoreTests"
        )
    ]
)
