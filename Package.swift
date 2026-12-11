// swift-tools-version: 6.4
import PackageDescription

// toy takes the Apple apps' channel core as any client would, through toy-box-apple's library products alone, and
// draws with Starling, the terminal UI framework, through its products. It takes each from its main branch at the
// revision Package.resolved records.
let package = Package(
    name: "toy",
    platforms: [.macOS("27.0")],
    products: [.executable(name: "toy", targets: ["Main"])],
    dependencies: [
        .package(url: "https://github.com/lostintangent/toy-box-apple", branch: "main"),
        .package(url: "https://github.com/lostintangent/starling", branch: "main"),
    ],
    targets: [
        // The app, in folders named for what a person sees.
        .target(name: "Toy", dependencies: [
            .product(name: "Starling", package: "starling"), .product(name: "StarlingSyntax", package: "starling"),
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
            "Toy",
            .product(name: "Starling", package: "starling"), .product(name: "StarlingTesting", package: "starling"),
            .product(name: "ToyBoxKit", package: "toy-box-apple"),
            .product(name: "ToyBoxClient", package: "toy-box-apple"),
        ], exclude: ["Snapshots"], swiftSettings: [.defaultIsolation(MainActor.self)]),
        // End-to-end tests of toy's key paths, which drive the built toy through a terminal against toy-box-apple's
        // demo server, as a person would. Building the tests builds toy beside them, so they don't link it.
        .testTarget(name: "E2ETests", dependencies: [
            .product(name: "Starling", package: "starling"), .product(name: "StarlingTesting", package: "starling"),
        ]),
        // ToyBench measures toy as a person meets it, launching the release binary against a server.
        .executableTarget(name: "ToyBench", dependencies: [
            .product(name: "Starling", package: "starling"), .product(name: "StarlingTesting", package: "starling"),
            .product(name: "ToyBoxKit", package: "toy-box-apple"),
        ], path: "Benchmarks/Toy"),
    ],
    swiftLanguageModes: [.v6]
)
