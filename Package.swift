// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Enso",
    platforms: [.macOS(.v14)],
    dependencies: [
        .package(url: "https://github.com/sparkle-project/Sparkle", from: "2.11.0"),
        .package(url: "https://github.com/MrKai77/Luminare.git", branch: "main")
    ],
    targets: [
        .executableTarget(name: "Enso", dependencies: [
            .product(name: "Sparkle", package: "Sparkle"),
            .product(name: "Luminare", package: "Luminare")
        ], linkerSettings: [.unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"])]),
        .testTarget(name: "EnsoTests", dependencies: ["Enso"])
    ]
)
