// swift-tools-version: 6.4
import PackageDescription

// toy takes the Apple apps' channel core as any client would, through toy-box-apple's library products alone, from
// its main branch at the revision Package.resolved records.
let package = Package(
    name: "toy",
    platforms: [.macOS("27.0")],
    products: [
        .executable(name: "toy", targets: ["Main"]),
        // Starling is a product of its own, so another app can take it and it can move to a repository of its own.
        .library(name: "Starling", targets: ["Starling"]),
    ],
    dependencies: [.package(url: "https://github.com/lostintangent/toy-box-apple", branch: "main")],
    targets: [
        // The terminal UI framework, which imports nothing from Toy Box.
        .target(name: "Starling"),
        // Starling's test kit: a test terminal that reads back what the renderer writes.
        .target(name: "StarlingTesting", dependencies: ["Starling"]),
        .testTarget(name: "StarlingTests", dependencies: ["Starling", "StarlingTesting", "StarlingFixture"],
                    exclude: ["Fixtures"]),
        // A Starling app the tests run in a terminal of its own, to see how it ends.
        .executableTarget(name: "StarlingFixture", dependencies: ["Starling"], path: "Tests/StarlingFixture"),
        // StarlingBench measures widths, wrapping, diffing and writing. Run it with swift run -c release StarlingBench.
        .executableTarget(name: "StarlingBench", dependencies: ["Starling"],
                          path: "Benchmarks/Starling"),
        // The app, in folders named for the spec's nouns.
        .target(name: "Toy", dependencies: [
            "Starling",
            .product(name: "ToyBoxKit", package: "toy-box-apple"),
            .product(name: "TranscriptKit", package: "toy-box-apple"),
            .product(name: "ToyBoxClient", package: "toy-box-apple"),
        ], swiftSettings: [.defaultIsolation(MainActor.self)]),
        // The toy executable. It has no bundle, so it carries its Info.plist inside, which names its version and keeps
        // its drafts and outbox in a folder of its own rather than the Mac app's.
        .executableTarget(
            name: "Main", dependencies: ["Toy"], exclude: ["Info.plist"],
            swiftSettings: [.defaultIsolation(MainActor.self)],
            linkerSettings: [.unsafeFlags([
                "-Xlinker", "-sectcreate", "-Xlinker", "__TEXT", "-Xlinker", "__info_plist",
                "-Xlinker", "\(Context.packageDirectory)/Sources/Main/Info.plist",
                // The install script, which `toy update` runs to update itself.
                "-Xlinker", "-sectcreate", "-Xlinker", "__TEXT", "-Xlinker", "__install_sh",
                "-Xlinker", "\(Context.packageDirectory)/scripts/install.sh",
            ])]
        ),
        // The app's own logic and its surfaces' snapshots, against servers that answer in-process.
        .testTarget(name: "ToyTests", dependencies: [
            "Toy", "Starling", "StarlingTesting",
            .product(name: "ToyBoxKit", package: "toy-box-apple"),
            .product(name: "ToyBoxClient", package: "toy-box-apple"),
        ], exclude: ["Snapshots"], swiftSettings: [.defaultIsolation(MainActor.self)]),
        // The spec's workflows, driven through a terminal against toy-box-apple's demo server, as a person would.
        .testTarget(name: "Workflows", dependencies: ["Main", "StarlingTesting"]),
        // ToyBench measures toy as a person meets it, launching the release binary against a server.
        .executableTarget(name: "ToyBench", dependencies: [
            "Starling", "StarlingTesting", .product(name: "ToyBoxKit", package: "toy-box-apple"),
        ], path: "Benchmarks/Toy"),
    ],
    swiftLanguageModes: [.v6]
)
