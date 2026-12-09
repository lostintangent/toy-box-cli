import Foundation
import Starling
import StarlingTesting

extension ToyBench {
    /// The memory `toy` holds with three servers, 200 channels between them, and a channel of 5,000 messages open, as
    /// Activity Monitor counts it. Two servers of quiet channels stand in beside the benchmark fixture. `toy` connects
    /// to one, which names the fixture and the other as its peers, opens the fixture's channel that needs you, and then
    /// 5,000 messages stream into it.
    static func memory(_ toy: String, server: String, data: String) async throws -> [Measurement] {
        let channels = try await catalog(server)
        let other = try await StandInServer(named: "studio", channels: 99, peers: [])
        let hub = try await StandInServer(named: "mini", channels: 98, peers: [server, other.address])
        let terminal = try PseudoTerminal(toy, arguments: [hub.address], environment: ["TOY_DATA": data])
        // The fixture's channels that need you count in the status bar once it's in, and the fixture and the other
        // server are the hub's peers together, so the dot that says every server is connected means all three are.
        try await terminal.wait(for: "three servers live") { screen in
            let bar = statusBar(of: screen)
            return bar.contains("●") && bar.contains("need")
        }

        // ⌥N opens the next channel that needs you, which only the fixture's are.
        try await terminal.press(Key("n", .alt))
        let first = try await terminal.wait(for: "a fixture's channel that needs you") { screen in
            channels.contains { statusBar(of: screen).contains($0.name) }
        }
        // The longest name the status bar holds, since one channel's name can hold another's.
        let channel = channels.filter { statusBar(ofText: first).contains($0.name) }.max { $0.name.count < $1.name.count }!

        var streamed = 0
        while streamed < 5_000 {
            let count = min(500, 5_000 - streamed)
            try await post(server, "/perf/messages?channel=\(channel.id)&count=\(count)")
            streamed += count
        }
        // The channel opens at its first unread message, so what streams in arrives below it, where the pill offers
        // ⌃J to go to the latest, which then follows the newest message.
        let arriving = try await terminal.wait(for: "message \(streamed), or the way to it", timeout: .seconds(600)) {
            [streamed] screen in
            shows(streamed, in: screen.screen) || screen.screen.contains(try! Regex("↓ (Latest|\\d+ new)"))
        }
        if !shows(streamed, in: arriving) {
            try await terminal.press(Key("j", .control))
            try await terminal.wait(for: "message \(streamed)", timeout: .seconds(600)) { [streamed] in
                shows(streamed, in: $0.screen)
            }
        }
        // Long enough for what the burst left behind to be let go.
        try await Task.sleep(for: .seconds(2))
        let footprint = footprint(of: terminal.processIdentifier)
        _ = try await terminal.quit()
        return [
            Measurement(name: "Memory with 3 servers, 200 channels and 5,000 messages open", unit: "MB",
                        value: footprint, bar: 60),
        ]
    }

    /// Whether `screen` shows the fixture's message `number`, which reads "update N:" or "pass N".
    private static func shows(_ number: Int, in screen: String) -> Bool {
        screen.contains(try! Regex("\\b(update|pass) \(number)\\b"))
    }
}
