import Foundation
import Starling
import StarlingTesting

extension ToyBench {
    /// Typing. `toy` runs full screen with the composer taking the keyboard, and the bench types a letter into it and
    /// deletes it, again and again, each key timed on the wall clock from the moment `toy` could read it to the first
    /// whole frame that shows it. The bar judges the median and the slowest in a hundred. Beside them is the CPU time
    /// `toy` spends on a key, which the Mac's load doesn't stretch.
    static func typing(_ toy: String, server: String, data: String, keys: Int) async throws -> [Measurement] {
        let terminal = try PseudoTerminal(toy, arguments: [server], environment: ["TOY_DATA": data])
        // Once the channel toy lands on shows its composer, Esc gives the composer the keyboard from the channel list.
        // A key straight after Esc would read as Alt.
        try await terminal.wait(for: "the open channel's composer") { draft(on: $0) != nil }
        try await terminal.press(.escape)
        try await terminal.wait(for: "the composer's keys") { $0.text(ofRow: $0.size.rows - 1).contains("⏎ send") }
        try await terminal.type("s")
        try await terminal.wait(for: "the draft “s”") { draft(on: $0) == "s" }

        var walls: [Double] = [], cpus: [Double] = []
        for key in 0..<(keys + warmUp) {
            let text = key % 2 == 0 ? "st" : "s"
            let shown = Moment()
            let cpu = cpuTime(of: terminal.processIdentifier)
            let start = key % 2 == 0 ? try await terminal.type("t") : try await terminal.press(.backspace)
            try await terminal.wait(for: "the draft “\(text)”") { screen in
                guard draft(on: screen) == text else { return false }
                shown.mark()
                return true
            }
            if key >= warmUp {
                walls.append(start.duration(to: shown.instant) / .milliseconds(1))
                cpus.append((cpuTime(of: terminal.processIdentifier) - cpu) / .milliseconds(1))
            }
        }
        _ = try await terminal.quit()
        cpus.sort()
        return [
            Measurement(name: "A key to its frame while typing", median: walls, bar: 2),
            Measurement(name: "A key to its frame, the slowest in a hundred", slowestInAHundred: walls, bar: 8),
            Measurement(name: "The CPU time a key costs", judges: .cpu, value: cpus[cpus.count / 2],
                        wall: walls.sorted()[walls.count / 2], slowestWall: walls.max() ?? 0, runs: keys, bar: nil),
        ]
    }

    /// The composer's one line of draft: the row above its bottom border, inside its rounded field.
    private static func draft(on screen: TestTerminal) -> String? {
        guard let border = (0..<screen.size.rows).last(where: { screen.text(ofRow: $0).contains("╰") }) else { return nil }
        let cells = screen.text(ofRow: border - 1).split(separator: "│", omittingEmptySubsequences: false)
        return cells.count >= 3 ? cells[cells.count - 2].trimmingCharacters(in: .whitespaces) : nil
    }
}
