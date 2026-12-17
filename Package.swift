// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Enso",
    platforms: [.macOS(.v14)],
    dependencies: [
        .package(url: "https://github.com/MrKai77/Luminare.git", branch: "main")
    ],
    targets: [
        .executableTarget(name: "Enso", dependencies: [
            .product(name: "Luminare", package: "Luminare")
        ]),
        .testTarget(name: "EnsoTests", dependencies: ["Enso"])
    ]
)
