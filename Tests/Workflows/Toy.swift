import Foundation
import Starling
import StarlingTesting

/// `toy` as a person runs it: the binary the tests built, or the one in `TOY`, full screen in a pseudo-terminal of
/// the test's own. It keeps what it saves in a folder of its own, which goes when the test lets it go.
final class Toy {
    let terminal: PseudoTerminal
    private let data = FileManager.default.temporaryDirectory.appending(path: "Workflows-\(UUID().uuidString)")

    init(_ arguments: [String], size: Size = Size(columns: 140, rows: 40)) throws {
        terminal = try PseudoTerminal(Self.binary().path, arguments: arguments, environment: ["TOY_DATA": data.path],
                                      size: size)
    }

    deinit {
        try? FileManager.default.removeItem(at: data)
    }

    private static func binary() throws -> URL {
        if let path = ProcessInfo.processInfo.environment["TOY"] { return URL(filePath: path) }
        let toy = Bundle(for: Toy.self).bundleURL.deletingLastPathComponent().appending(path: "toy")
        guard FileManager.default.isExecutableFile(atPath: toy.path) else {
            throw PseudoTerminal.Failure("There's no toy at \(toy.path).")
        }
        return toy
    }
}
