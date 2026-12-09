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

extension Toy {
    /// Performs one of the palette's actions as a person does: ⌃K, its name, and Enter once the palette has chosen it.
    func perform(_ action: String) async throws {
        try await terminal.press(Key("k", .control))
        try await terminal.wait(for: "the palette") { $0.screen.contains("↑↓ choose") }
        try await terminal.type(action)
        // The chosen row starts with the palette's bar, then the action's glyph and its name.
        try await terminal.wait(for: "\(action), chosen in the palette") { screen in
            (0..<screen.size.rows).contains { row in
                let text = screen.text(ofRow: row)
                guard let name = text.range(of: action), let bar = text[..<name.lowerBound].lastIndex(of: "▌") else {
                    return false
                }
                return text[text.index(after: bar)..<name.lowerBound].split(separator: " ").count == 1
            }
        }
        try await terminal.press(.enter)
    }
}

extension TestTerminal {
    /// The first line of the composer's draft: the row above its bottom border, inside its rounded field. An empty
    /// draft shows the composer's prompt.
    var draft: String? {
        guard let border = (0..<size.rows).last(where: { text(ofRow: $0).contains("╰") }) else { return nil }
        let cells = text(ofRow: border - 1).split(separator: "│", omittingEmptySubsequences: false)
        return cells.count >= 3 ? cells[cells.count - 2].trimmingCharacters(in: .whitespaces) : nil
    }
}
