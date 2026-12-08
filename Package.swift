// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "toy",
    platforms: [.macOS("27.0")],
    products: [
        .executable(name: "toy", targets: ["Main"]),
        // Starling is a product of its own, so another app can take it and it can move to a repository of its own.
        .library(name: "Starling", targets: ["Starling"]),
    ],
    targets: [
        // The terminal UI framework, which imports nothing from Toy Box.
        .target(name: "Starling"),
        // The app, in folders named for the spec's nouns.
        .target(name: "Toy", dependencies: ["Starling"], swiftSettings: [.defaultIsolation(MainActor.self)]),
        // The toy executable.
        .executableTarget(name: "Main", dependencies: ["Toy"], swiftSettings: [.defaultIsolation(MainActor.self)]),
    ],
    swiftLanguageModes: [.v6]
)
