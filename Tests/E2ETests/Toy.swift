import Foundation
import Starling
import StarlingTesting

/// `toy` as a person runs it: the binary the tests built, the one in `TOY`, or a `binary` of the test's own, full
/// screen in a pseudo-terminal of the test's own, or inside tmux there. It keeps what it saves in a folder of its own,
/// which goes when the test lets it go.
final class Toy {
    let terminal: PseudoTerminal
    private let data = FileManager.default.temporaryDirectory.appending(path: "E2ETests-\(UUID().uuidString)")
    /// tmux's socket, short enough for a socket's path, which tmux leaves behind.
    private let socket = "/tmp/toy-e2e-\(UUID().uuidString.prefix(8)).tmux"

    init(_ arguments: [String], size: Size = Size(columns: 140, rows: 40), insideTmux: Bool = false,
         binary: URL? = nil, environment: [String: String] = [:]) throws {
        guard insideTmux else {
            terminal = try PseudoTerminal((binary ?? Self.binary()).path, arguments: arguments,
                                          environment: environment.merging(["TOY_DATA": data.path]) { $1 }, size: size)
            return
        }
        // A tmux server of the test's own, with tmux's defaults, which ends once the test's terminal lets it go, and
        // ends toy with it. -u keeps it writing UTF-8 whatever the locale.
        try FileManager.default.createDirectory(at: data, withIntermediateDirectories: true)
        let configuration = data.appending(path: "tmux.conf")
        try "set -g exit-unattached on\n".write(to: configuration, atomically: true, encoding: .utf8)
        terminal = try PseudoTerminal(Self.tmux(), arguments: [
            "-u", "-S", socket, "-f", configuration.path,
            "new-session", "-e", "TOY_DATA=\(data.path)", Self.binary().path,
        ] + arguments, size: size)
    }

    deinit {
        try? FileManager.default.removeItem(at: data)
        try? FileManager.default.removeItem(atPath: socket)
    }

    static func binary() throws -> URL {
        if let path = ProcessInfo.processInfo.environment["TOY"] { return URL(filePath: path) }
        let toy = Bundle(for: Toy.self).bundleURL.deletingLastPathComponent().appending(path: "toy")
        guard FileManager.default.isExecutableFile(atPath: toy.path) else {
            throw PseudoTerminal.Failure("There's no toy at \(toy.path).")
        }
        return toy
    }

    private static func tmux() throws -> String {
        let folders = (ProcessInfo.processInfo.environment["PATH"] ?? "").split(separator: ":")
        guard let tmux = folders.map({ "\($0)/tmux" }).first(where: FileManager.default.isExecutableFile(atPath:)) else {
            throw PseudoTerminal.Failure("There's no tmux on the PATH.")
        }
        return tmux
    }
}

extension Toy {
    /// The transcript's rows: right of the channel list, down to the row above presence, which moves.
    static func transcript(of screen: TestTerminal) -> [String] {
        let rows = (0..<screen.size.rows).map(screen.text(ofRow:))
        let composer = rows.firstIndex { $0.contains("╭") } ?? rows.count
        return rows.prefix(max(0, composer - 1)).map { row in
            row.firstIndex(of: "│").map { String(row[row.index(after: $0)...]) } ?? row
        }
    }

    /// The transcript once it has held still for half a second, as when its pictures have drawn.
    func settledTranscript() async throws -> [String] {
        final class Last: @unchecked Sendable {
            var rows: [String] = []
            var since = ContinuousClock.now
        }
        let last = Last()
        try await terminal.wait(for: "the transcript holding still") { screen in
            let rows = Toy.transcript(of: screen)
            if rows != last.rows { (last.rows, last.since) = (rows, .now) }
            return last.since.duration(to: .now) >= .milliseconds(500)
        }
        return last.rows
    }
}

extension Toy {
    /// Performs one of the palette's actions as a person does: ⌃K, its name, and Enter once the palette has chosen it.
    func perform(_ action: String) async throws {
        try await terminal.press(Key("k", .control))
        try await terminal.wait(for: "the palette") { $0.screen.contains("↑↓ choose") }
        try await terminal.type(action)
        // The chosen row starts with the palette's bar, then the action's glyph and its name, which the rows under the
        // palette can hold too.
        try await terminal.wait(for: "\(action), chosen in the palette") { screen in
            (0..<screen.size.rows).contains { row in
                let text = screen.text(ofRow: row)
                return text.ranges(of: action).contains { name in
                    guard let bar = text[..<name.lowerBound].lastIndex(of: "▌") else { return false }
                    return text[text.index(after: bar)..<name.lowerBound].split(separator: " ").count == 1
                }
            }
        }
        try await terminal.press(.enter)
    }
}

extension TestTerminal {
    /// The status bar: the last row, which names the open channel and holds the keys.
    var statusBar: String { text(ofRow: size.rows - 1) }

    /// The first line of the composer's draft: the row above its bottom border, inside its rounded field. An empty
    /// draft shows the composer's prompt.
    var draft: String? {
        guard let border = (0..<size.rows).last(where: { text(ofRow: $0).contains("╰") }) else { return nil }
        let cells = text(ofRow: border - 1).split(separator: "│", omittingEmptySubsequences: false)
        return cells.count >= 3 ? cells[cells.count - 2].trimmingCharacters(in: .whitespaces) : nil
    }
}
