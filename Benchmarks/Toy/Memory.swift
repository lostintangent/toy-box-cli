import Foundation
import Starling
import StarlingTesting

extension ToyBench {
    /// The memory `toy` holds with three servers, 200 channels between them, and a channel of 5,000 messages open, as
    /// Activity Monitor counts it once it settles, and the most it held along the way. Two servers of quiet channels
    /// stand in beside the benchmark fixture. `toy` connects to one, which names the fixture and the other as its
    /// peers, opens the fixture's channel that needs you, and then 5,000 messages stream into it.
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
        let footprint = try await settledFootprint(of: terminal.processIdentifier)
        let peak = peakFootprint(of: terminal.processIdentifier)
        _ = try await terminal.quit()
        return [
            Measurement(name: "Memory with 3 servers, 200 channels and 5,000 messages open", unit: "MB",
                        value: footprint, bar: 60),
            // What a person sees in the first minute after the burst, before what it freed goes back to macOS.
            Measurement(name: "Memory with 3 servers, 200 channels and 5,000 messages open, at its most", unit: "MB",
                        value: peak, bar: nil),
        ]
    }

    /// A process's footprint once it stops falling: read every half second until 40 s pass without it falling by more
    /// than a megabyte, or for two minutes at most. What the burst freed goes back to macOS in stages over the next
    /// minute, as the kernel reclaims what malloc let go of, and the footprint counts it until then, so a reading at a
    /// fixed moment lands anywhere between 200 and 300 MB. Its stages come as much as 35 s apart.
    private static func settledFootprint(of process: pid_t) async throws -> Double {
        let start = ContinuousClock.now
        var low = footprint(of: process), fell = start
        while start.duration(to: .now) < .seconds(120), fell.duration(to: .now) < .seconds(40) {
            try await Task.sleep(for: .milliseconds(500))
            let now = footprint(of: process)
            if now < low - 1 { (low, fell) = (now, .now) }
        }
        return footprint(of: process)
    }

    /// Whether `screen` shows the fixture's message `number`, which reads "update N:" or "pass N".
    private static func shows(_ number: Int, in screen: String) -> Bool {
        screen.contains(try! Regex("\\b(update|pass) \(number)\\b"))
    }
}
