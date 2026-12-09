import Foundation
import Starling
import StarlingTesting
import Synchronization

extension ToyBench {
    /// `toy` full screen on the channel it opens, first at rest and then with one agent at work, each sampled for a
    /// few seconds once it has settled:
    /// - At rest: nobody works in any channel, so nothing on screen moves. `toy` should draw no frames and do no work
    ///   beyond reading the server's keepalives, so the bar judges the frames and the CPU sits beside them.
    /// - One agent working: its spinners turn in the top bar, the list and presence, and presence's words shimmer.
    ///   The bar judges the share of a core `toy` spends on it, and the bytes it writes a frame.
    static func atRest(_ toy: String, server: String, data: String) async throws -> [Measurement] {
        let channels = try await catalog(server)
        let terminal = try PseudoTerminal(toy, arguments: [server], environment: ["TOY_DATA": data])
        let first = try await terminal.wait(for: "the open channel") { screen in
            channels.contains { topBar(of: screen).contains($0.name) }
        }
        // The longest name the top bar holds, since one channel's name can hold another's.
        let channel = channels.filter { topBar(ofText: first).contains($0.name) }.max { $0.name.count < $1.name.count }!
        let duration = Duration.seconds(5)

        // The fixture's channels share their members, so nobody working in this one leaves nobody working anywhere.
        try await post(server, "/perf/working?channel=\(channel.id)&count=0")
        try await terminal.wait(for: "nobody working") { !topBar(of: $0).contains("working") }
        let rest = try await sample(terminal, for: duration)

        try await post(server, "/perf/working?channel=\(channel.id)&count=1")
        try await terminal.wait(for: "an agent working") { topBar(of: $0).contains("working") }
        let working = try await sample(terminal, for: duration)
        _ = try await terminal.quit()

        return [
            Measurement(name: "CPU at rest", unit: "% of a core", value: rest.cpu, bar: nil),
            Measurement(name: "Frames at rest", unit: "frames", value: Double(rest.frames.count), bar: 0),
            Measurement(name: "CPU with an agent working", unit: "% of a core", value: working.cpu, bar: 1),
            Measurement(name: "Bytes a frame with an agent working", unit: "KB",
                        value: working.frames.bytesAFrame / 1_000, bar: 2),
            Measurement(name: "Frames a second with an agent working", unit: "frames",
                        value: working.frames.perSecond, bar: nil),
        ]
    }

    /// The share of a core `toy` spends over `duration`, and the frames it draws, once a second has passed for
    /// anything easing to finish. The terminal reads throughout, as a terminal does, so `toy` never waits to write.
    private static func sample(_ terminal: PseudoTerminal, for duration: Duration) async throws
        -> (cpu: Double, frames: Frames) {
        let settled = ContinuousClock.now.advanced(by: .seconds(1))
        try await terminal.wait(for: "a second to settle", timeout: .seconds(3)) { _ in .now >= settled }
        let frames = Frames()
        let cpu = cpuTime(of: terminal.processIdentifier)
        let start = ContinuousClock.now
        try await terminal.wait(for: "\(duration) of frames", timeout: duration * 2) { screen in
            frames.count(screen.bytesRead)
            return start.duration(to: .now) >= duration
        }
        return ((cpuTime(of: terminal.processIdentifier) - cpu) / start.duration(to: .now) * 100, frames)
    }

    /// The frames a terminal read while a sample ran, each told by the bytes it had read when a whole frame was on
    /// screen.
    final class Frames: Sendable {
        private struct Tally {
            var first: (bytes: Int, at: ContinuousClock.Instant)?
            var last = (bytes: 0, at: ContinuousClock.now)
            var frames = 0
        }

        private let tally = Mutex(Tally())

        func count(_ bytesRead: Int) {
            tally.withLock { tally in
                guard tally.first != nil else {
                    tally.first = (bytesRead, .now)
                    tally.last = (bytesRead, .now)
                    return
                }
                guard bytesRead > tally.last.bytes else { return }
                tally.frames += 1
                tally.last = (bytesRead, .now)
            }
        }

        var count: Int { tally.withLock(\.frames) }

        var bytesAFrame: Double {
            tally.withLock { tally in
                guard let first = tally.first, tally.frames > 0 else { return 0 }
                return Double(tally.last.bytes - first.bytes) / Double(tally.frames)
            }
        }

        var perSecond: Double {
            tally.withLock { tally in
                guard let first = tally.first, tally.frames > 0 else { return 0 }
                return Double(tally.frames) / (first.at.duration(to: tally.last.at) / .seconds(1))
            }
        }
    }
}
