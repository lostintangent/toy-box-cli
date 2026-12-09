import Foundation
import Starling
import StarlingTesting

extension ToyBench {
    /// Typing. `toy` runs full screen with the channel list's filter open, and the bench types a letter into it and
    /// deletes it, again and again, each key timed on the wall clock from the moment `toy` could read it to the first
    /// whole frame that shows it. The bar judges the median and the slowest in a hundred. Beside them is the CPU time
    /// `toy` spends on a key, which the Mac's load doesn't stretch. The filter is a text field as the composer is, and
    /// the composer takes its place here once it lands.
    static func typing(_ toy: String, server: String, data: String, keys: Int) async throws -> [Measurement] {
        let terminal = try PseudoTerminal(toy, arguments: [server], environment: ["TOY_DATA": data])
        // The filter takes the place of the list's heading.
        let list = try await terminal.wait(for: "the channel list") { $0.screen.contains("Channels") }
        let row = list.split(separator: "\n", omittingEmptySubsequences: false).firstIndex { $0.contains("Channels") }!
        try await terminal.press(Key("/"))
        try await terminal.wait(for: "the filter") { filter(of: $0, row: row) == "Filter channels" }
        try await terminal.type("s")
        try await terminal.wait(for: "the filter holding “s”") { filter(of: $0, row: row) == "s" }

        var walls: [Double] = [], cpus: [Double] = []
        for key in 0..<(keys + warmUp) {
            let text = key % 2 == 0 ? "st" : "s"
            let shown = Moment()
            let cpu = cpuTime(of: terminal.processIdentifier)
            let start = key % 2 == 0 ? try await terminal.type("t") : try await terminal.press(.backspace)
            try await terminal.wait(for: "the filter holding “\(text)”") { screen in
                guard filter(of: screen, row: row) == text else { return false }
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

    /// The filter's text, in its row up to the channel list's edge.
    private static func filter(of screen: TestTerminal, row: Int) -> String {
        String(screen.text(ofRow: row).prefix { $0 != "│" }).trimmingCharacters(in: .whitespaces)
    }
}
