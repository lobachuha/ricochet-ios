// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "PistolDuel",
    platforms: [.iOS(.v17), .macOS(.v13)],
    products: [
        .library(name: "PistolDuelCore", targets: ["PistolDuelCore"]),
        .executable(name: "PistolDuelCoreChecks", targets: ["PistolDuelCoreChecks"])
    ],
    targets: [
        .target(name: "PistolDuelCore", path: "Sources/PistolDuelCore"),
        .executableTarget(name: "PistolDuelCoreChecks", dependencies: ["PistolDuelCore"], path: "Scripts/CoreChecks")
    ]
)
