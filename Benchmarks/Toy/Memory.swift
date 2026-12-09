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
        // The composer's keys say toy has landed, so ⌥N can't race the channel it lands on.
        let landed = try await terminal.wait(for: "three servers live, and toy landed") { screen in
            let bar = statusBar(of: screen)
            return bar.contains("●") && bar.contains("need") && bar.contains("⌃G editor")
        }
        // The longest name the status bar holds, since one channel's name can hold another's.
        @Sendable func named(_ screen: String) -> Channel? {
            channels.filter { statusBar(ofText: screen).contains($0.name) }.max { $0.name.count < $1.name.count }
        }
        let landedOn = named(landed)?.id

        // ⌥N opens the next channel that needs you, which only the fixture's are.
        try await terminal.press(Key("n", .alt))
        let first = try await terminal.wait(for: "the fixture's channel ⌥N opened") { screen in
            named(screen.text(ofRow: screen.size.rows - 1)).map { $0.id != landedOn } ?? false
        }
        let channel = named(first)!

        // The fixture numbers what it streams into a channel on from what it streamed there before, as an earlier
        // scenario may have, so the last message's number is its sequence past the channel's own.
        var streamed = 0, last = channel.latestSequence
        while streamed < 5_000 {
            let count = min(500, 5_000 - streamed)
            last = try await post(server, "/perf/messages?channel=\(channel.id)&count=\(count)") ?? last
            streamed += count
        }
        let number = last - channel.latestSequence
        // The channel opens at its first unread message, so what streams in arrives below it, where the pill offers
        // ⌃J to go to the latest, which then follows the newest message.
        let arriving = try await terminal.wait(for: "message \(number), or the way to it", timeout: .seconds(600)) {
            screen in
            shows(number, in: screen.screen) || screen.screen.contains(try! Regex("↓ (Latest|\\d+ new)"))
        }
        if !shows(number, in: arriving) {
            try await terminal.press(Key("j", .control))
            try await terminal.wait(for: "message \(number)", timeout: .seconds(600)) { shows(number, in: $0.screen) }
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
