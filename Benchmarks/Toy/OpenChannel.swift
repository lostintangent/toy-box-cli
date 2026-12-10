import Foundation
import Starling
import StarlingTesting
import Synchronization

extension ToyBench {
    /// `toy` full screen on the channel it opens, as the benchmark fixture changes it, timed on the wall clock a
    /// person waits:
    /// - A status: the fixture changes how many agents work in the channel, timed from asking for the change to the
    ///   first whole frame whose presence row shows it.
    /// - A message: the fixture streams an agent's message, timed to the first frame that shows its text.
    /// - A burst: 5,000 messages stream in as fast as the fixture sends them, timed in the CPU time `toy` spends
    ///   until the frame that shows the last, and then a message again, now in 5,000.
    /// - Scrolling: once they're in, the wheel scrolls up a notch every 60th of a second, each timed to the frame
    ///   that shows it and counted in the instructions `toy` retires until the next. The bar judges the most a notch
    ///   takes against what a performance core retires in a 60th of a second, since a notch slower than that drops a
    ///   frame. It judges instructions rather than time because macOS runs `toy` on an efficiency core now and then
    ///   on a busy Mac, where the same work takes about four times as long. Its median and slowest on the wall clock
    ///   sit beside it.
    ///
    /// Each event is timed from the moment the bench asks the fixture for it, so the request's round trip on loopback
    /// counts beside the event's last byte.
    static func openChannel(_ toy: String, server: String, data: String, runs: Int) async throws -> [Measurement] {
        let channels = try await catalog(server)
        let size = Size(columns: 140, rows: 40)
        let terminal = try PseudoTerminal(toy, arguments: [server], environment: ["TOY_DATA": data], size: size)
        let first = try await terminal.wait(for: "the open channel and who's working in it") { screen in
            let statusBar = statusBar(of: screen)
            return presence(of: screen) != nil && channels.contains { statusBar.contains($0.name) }
        }
        // The longest name the status bar holds, since one channel's name can hold another's.
        let named = channels.filter { statusBar(ofText: first).contains($0.name) }
        let channel = named.max { $0.name.count < $1.name.count }!.id

        // Each change alternates the count, so every run's frame differs from the one before it.
        var previous = presence(ofText: first)
        var statuses: [Double] = []
        for run in 0..<(runs + warmUp) {
            let shown = Moment()
            let start = ContinuousClock.now
            try await post(server, "/perf/working?channel=\(channel)&count=\(run % 2 == 0 ? 1 : 5)")
            let screen = try await terminal.wait(for: "the new working count") { [previous] screen in
                guard presence(of: screen) != previous else { return false }
                shown.mark()
                return true
            }
            previous = presence(ofText: screen)
            if run >= warmUp { statuses.append(start.duration(to: shown.instant) / .milliseconds(1)) }
        }

        // The fixture numbers the messages it streams into a channel from 1, and each one's text names its number.
        var streamed = 0
        /// Streams `runs` messages one at a time, each timed to the frame that shows it.
        func message() async throws -> [Double] {
            var times: [Double] = []
            for run in 0..<(runs + warmUp) {
                streamed += 1
                let shown = Moment()
                let start = ContinuousClock.now
                try await post(server, "/perf/messages?channel=\(channel)&count=1")
                try await terminal.wait(for: "message \(streamed)") { [streamed] screen in
                    guard showsMessage(streamed, on: screen) else { return false }
                    shown.mark()
                    return true
                }
                if run >= warmUp { times.append(start.duration(to: shown.instant) / .milliseconds(1)) }
            }
            return times
        }
        let messages = try await message()

        // 5,000 messages, in the fixture's batches of 500 at most.
        let batch = 500
        let burst = ContinuousClock.now, burstCPU = cpuTime(of: terminal.processIdentifier)
        while streamed < 5_000 {
            let count = min(batch, 5_000 - streamed)
            try await post(server, "/perf/messages?channel=\(channel)&count=\(count)")
            streamed += count
        }
        let caughtUp = Moment()
        try await terminal.wait(for: "message \(streamed)", timeout: .seconds(600)) { [streamed] in
            guard showsMessage(streamed, on: $0) else { return false }
            caughtUp.mark()
            return true
        }
        let burstWall = burst.duration(to: caughtUp.instant) / .milliseconds(1)
        let burstCPUTime = (cpuTime(of: terminal.processIdentifier) - burstCPU) / .milliseconds(1)
        let messagesAtLength = try await message()
        var shownText = try await terminal.wait(for: "a whole frame") { _ in true }

        // A wheel notch over the transcript's middle, in SGR's encoding.
        let notch = "\u{1b}[<64;\(size.columns * 2 / 3);\(size.rows / 2)M"
        let frame = Duration.seconds(1) / 60
        var notches: [Double] = [], work: [Double] = []
        for run in 0..<(runs * 4 + warmUp) {
            let shown = Moment()
            let start = ContinuousClock.now, retired = instructions(of: terminal.processIdentifier)
            try await terminal.type(notch)
            shownText = try await terminal.wait(for: "the transcript scrolled") { [shownText] screen in
                guard withoutSpinners(screen.screen) != withoutSpinners(shownText) else { return false }
                shown.mark()
                return true
            }
            try await Task.sleep(until: start.advanced(by: frame))
            // What toy does after the frame counts too, until the next notch.
            if run >= warmUp {
                notches.append(start.duration(to: shown.instant) / .milliseconds(1))
                work.append(Double(instructions(of: terminal.processIdentifier) - retired) / 1_000_000)
            }
        }
        _ = try await terminal.quit()

        let walls = notches.sorted()
        return [
            Measurement(name: "A status to its frame", median: statuses, bar: 16),
            Measurement(name: "A message to its frame", median: messages, bar: 16),
            Measurement(name: "A message to its frame in 5,000 messages", median: messagesAtLength, bar: 16),
            // Only toy's CPU time is its own, since a terminal that reads slowly holds up its writes.
            Measurement(name: "5,000 messages streamed in", judges: .cpu, value: burstCPUTime, wall: burstWall,
                        slowestWall: burstWall, runs: 1, bar: nil),
            // A 60th of a second on a performance core of the reference Mac, an M1 Max, which retires this work at
            // about 1.5 instructions a cycle at 3.2 GHz.
            Measurement(name: "A wheel notch to its frame in 5,000 messages", unit: "M instructions",
                        judges: .instructions, value: work.max() ?? 0, wall: walls[walls.count / 2],
                        slowestWall: walls.last ?? 0, runs: walls.count, bar: 80),
        ]
    }

    static let warmUp = 3

    /// Whether the screen shows the text of the fixture's message `number`, which reads "update N:" or "pass N".
    private static func showsMessage(_ number: Int, on screen: TestTerminal) -> Bool {
        screen.screen.contains(try! Regex("\\b(update|pass) \(number)\\b"))
    }

    /// The presence row's words, which say who's working, or nil while nobody is.
    static func presence(of screen: TestTerminal) -> String? { presence(ofText: screen.screen) }

    static func presence(ofText screen: String) -> String? {
        screen.split(separator: "\n").first { $0.contains(" is working") || $0.contains(" are working") }.map(String.init)
    }

    /// The status bar's text, which names the open channel, without its spinners, which turn on their own.
    static func statusBar(of screen: TestTerminal) -> String { statusBar(ofText: screen.text(ofRow: screen.size.rows - 1)) }

    static func statusBar(ofText screen: String) -> String {
        withoutSpinners(String(screen.split(separator: "\n", omittingEmptySubsequences: false).last ?? ""))
    }

    static func withoutSpinners(_ text: String) -> String {
        var text = String(text.unicodeScalars.filter { !(0x2800...0x28FF).contains($0.value) }.map(Character.init))
        while text.last == " " { text.removeLast() }
        return text
    }

    /// When the frame a run waited for showed, noted on the pseudo-terminal's queue as it reads the frame.
    final class Moment: Sendable {
        private let shown = Mutex<ContinuousClock.Instant?>(nil)
        func mark() { shown.withLock { $0 = .now } }
        var instant: ContinuousClock.Instant { shown.withLock { $0 } ?? .now }
    }

    struct Channel: Decodable, Sendable {
        let id: String
        let name: String
        /// The newest sequence the fixture's own copy holds, which what it streams numbers on from.
        let latestSequence: Int
    }

    /// The server's channels.
    static func catalog(_ server: String) async throws -> [Channel] {
        struct Catalog: Decodable { let channels: [Channel] }
        let (body, _) = try await URLSession.shared.data(from: URL(string: "\(server)/api/v1/channels")!)
        return try JSONDecoder().decode(Catalog.self, from: body).channels
    }

    /// Asks the fixture for a change, and returns the sequence of the last message it streams, when it streams any.
    @discardableResult
    static func post(_ server: String, _ path: String) async throws -> Int? {
        struct Streaming: Decodable { let last: Int }
        var request = URLRequest(url: URL(string: server + path)!)
        request.httpMethod = "POST"
        let (body, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            fail("The fixture refused \(path): \(String(decoding: body, as: UTF8.self))")
        }
        return try? JSONDecoder().decode(Streaming.self, from: body).last
    }
}

extension ToyBench.Measurement {
    /// Times on the wall clock whose median the bar judges.
    init(name: String, median times: [Double], bar: Double?) {
        let times = times.sorted()
        self.init(name: name, judges: .wall, value: times[times.count / 2], wall: times[times.count / 2],
                  slowestWall: times.last ?? 0, runs: times.count, bar: bar)
    }

    /// Times on the wall clock whose 99th percentile the bar judges.
    init(name: String, slowestInAHundred times: [Double], bar: Double) {
        let times = times.sorted()
        self.init(name: name, judges: .wall, value: times[(times.count - 1) * 99 / 100], wall: times[times.count / 2],
                  slowestWall: times.last ?? 0, runs: times.count, bar: bar)
    }
}
