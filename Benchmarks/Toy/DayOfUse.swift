import Foundation
import Starling
import StarlingTesting

extension ToyBench {
    /// The probe's answers as Ghostty gives them, with its kitty images and 20 by 44 pixel cells, so the avatars, the
    /// pin and the pictures are images, as they are for most of the people who use `toy`.
    static let ghostty = "\u{1b}[?2026;2$y\u{1b}[?2031;2$y\u{1b}[?2048;2$y\u{1b}_Gi=31;OK\u{1b}\\"
        + "\u{1b}_Gi=32,e=T,U=1;OK\u{1b}\\\u{1b}P>|ghostty 1.2.0\u{1b}\\"
        + "\u{1b}]10;rgb:ffff/ffff/ffff\u{1b}\\\u{1b}]11;rgb:2828/2c2c/3434\u{1b}\\\u{1b}[6;44;20t\u{1b}[?62;22c"

    /// The memory `toy` holds after a day of use, as Activity Monitor counts it, in a terminal that answers as Ghostty
    /// does: three servers, as in the memory benchmark, and a person going through the fixture's channels at 200
    /// columns, 24 visits in all, each opened from the palette, paged back through its history and walked down its
    /// overview, then leaving `toy` to sit. So a channel kept after you leave it shows as growth. It measures the
    /// footprint once `toy` has been idle a few seconds, and the most it held along the way.
    static func dayOfUse(_ toy: String, server: String, data: String) async throws -> [Measurement] {
        let channels = try await catalog(server)
        let other = try await StandInServer(named: "studio", channels: 99, peers: [])
        let hub = try await StandInServer(named: "mini", channels: 98, peers: [server, other.address])
        let terminal = try PseudoTerminal(toy, arguments: [hub.address],
                                          environment: ["TOY_DATA": data, "COLORTERM": "truecolor"],
                                          size: Size(columns: 200, rows: 50), answers: ghostty)
        // Every server is live, the fixture's requests are counted, and toy has landed, with the composer's keys.
        try await terminal.wait(for: "three servers live, and toy landed") { screen in
            let bar = statusBar(of: screen)
            return bar.contains("●") && bar.contains("need") && bar.contains("⌃G editor")
        }
        // Each key waits for what it shows, since an Esc sent right before another key reads as Alt with it.
        func press(_ key: Key, until what: String, _ shows: @escaping @Sendable (TestTerminal) -> Bool) async throws {
            try await terminal.press(key)
            try await terminal.wait(for: what, until: shows)
        }
        for channel in Array(repeating: channels, count: 8).joined() {
            // The palette lists the channels that aren't open, so the one `toy` landed on is already there.
            let screen = try await terminal.wait(for: "a frame") { _ in true }
            if !statusBar(ofText: screen).contains(channel.name) {
                try await press(Key("k", .control), until: "the palette") { statusBar(of: $0).contains("⎋ close") }
                try await terminal.type(channel.name)
                try await terminal.wait(for: "\(channel.name) typed") { $0.screen.contains("› \(channel.name)") }
                try await press(.enter, until: "\(channel.name) open, with the composer") { screen in
                    let bar = statusBar(of: screen)
                    return bar.contains(channel.name) && bar.contains("⌃G editor")
                }
            }
            // Paging back loads older history where there's more, and ⌃J comes back to the latest.
            for _ in 0..<4 {
                try await terminal.press(.pageUp)
                try await terminal.wait(for: "a frame") { _ in true }
            }
            try await terminal.press(Key("j", .control))
            // From the messages, → walks the overview's rows.
            try await press(.escape, until: "browsing") { statusBar(of: $0).contains("panes") }
            try await press(.right, until: "the overview") { statusBar(of: $0).contains("← messages") }
            for _ in 0..<12 {
                try await terminal.press(Key("j"))
                try await terminal.wait(for: "a frame") { _ in true }
            }
            try await press(.escape, until: "browsing again") { statusBar(of: $0).contains("panes") }
            try await press(.escape, until: "the composer") { statusBar(of: $0).contains("⌃G editor") }
        }
        let peak = peakFootprint(of: terminal.processIdentifier)
        // Long enough for `toy` to settle and give back what it can once it's idle.
        try await Task.sleep(for: .seconds(5))
        let footprint = footprint(of: terminal.processIdentifier)
        _ = try await terminal.quit()
        return [
            Measurement(name: "Memory after a day of use, idle", unit: "MB", value: footprint, bar: 40),
            Measurement(name: "Memory after a day of use, at its most", unit: "MB", value: peak, bar: nil),
        ]
    }
}
