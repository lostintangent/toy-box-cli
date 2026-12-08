import Foundation

/// ToyBench measures `toy` as a person meets it, by launching the release binary in `TOY` against a
/// Toy Box server: the one in `TOY_SERVER`, which `scripts/bench.sh` starts, or else toy-box-apple's
/// demo server on its own port.
///
///     ToyBench [--report FILE] [--server ADDRESS] [--runs N]
@main
struct ToyBench {
    struct Measurement: Encodable {
        let name: String
        let unit = "ms"
        /// The median, which the bar judges.
        let value: Double
        let slowest: Double
        let runs: Int
        let bar: Double?
    }

    static func main() throws {
        var arguments = CommandLine.arguments.dropFirst()
        var report: String?
        var server = ProcessInfo.processInfo.environment["TOY_SERVER"] ?? "http://127.0.0.1:3210"
        var runs = 30
        while let argument = arguments.popFirst() {
            switch argument {
            case "--report": report = arguments.popFirst()
            case "--server": server = arguments.popFirst() ?? server
            case "--runs": runs = arguments.popFirst().flatMap(Int.init) ?? runs
            default: fail("ToyBench doesn't take \(argument).")
            }
        }
        guard let toy = ProcessInfo.processInfo.environment["TOY"] else { fail("Set TOY to the release toy's path.") }
        guard launch(toy, ["--once", server]).status == 0 else {
            fail("ToyBench needs a Toy Box server at \(server), such as toy-box-apple's demo server: bun run demo.")
        }

        let measurements = [
            // Until toy draws, launching to its version is the floor under its first frame: loading the binary
            // and every framework it links.
            measure("Launch to toy's first output", bar: nil, runs: runs) { launch(toy, ["--version"]) },
            measure("Launch to a live channel list", bar: 150, runs: runs) { launch(toy, ["--once", server]) },
        ]
        for measurement in measurements {
            print("\(measurement.name): \(format(measurement.value)) ms median, \(format(measurement.slowest)) ms slowest")
        }
        if let report {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            try encoder.encode(["measurements": measurements]).write(to: URL(filePath: report))
        }
    }

    /// Launches `toy` a few times to warm the caches, then `runs` times, timing each until its first output.
    static func measure(_ name: String, bar: Double?, runs: Int, _ launch: () -> (status: Int32, firstOutput: Duration)) -> Measurement {
        for _ in 0..<3 { _ = launch() }
        let times = (0..<runs).map { _ in
            let run = launch()
            if run.status != 0 { fail("\(name) failed, with a wait status of \(run.status).") }
            return run.firstOutput / .milliseconds(1)
        }.sorted()
        return Measurement(name: name, value: times[times.count / 2], slowest: times.last ?? 0, runs: runs, bar: bar)
    }

    /// Runs `toy` to its end, timing from the moment it's spawned to the first byte it writes, and returns its wait
    /// status, which is 0 only when it exits successfully.
    static func launch(_ toy: String, _ arguments: [String]) -> (status: Int32, firstOutput: Duration) {
        var output: [Int32] = [0, 0]
        guard pipe(&output) == 0 else { fail("Couldn't open a pipe.") }
        var actions = posix_spawn_file_actions_t(bitPattern: 0)
        posix_spawn_file_actions_init(&actions)
        posix_spawn_file_actions_adddup2(&actions, output[1], STDOUT_FILENO)
        posix_spawn_file_actions_addclose(&actions, output[0])
        posix_spawn_file_actions_addopen(&actions, STDERR_FILENO, "/dev/null", O_WRONLY, 0)
        let argv = ([toy] + arguments).map { strdup($0) } + [nil]
        let environment = ProcessInfo.processInfo.environment.map { strdup("\($0.key)=\($0.value)") } + [nil]
        defer {
            for pointer in argv + environment { free(pointer) }
            posix_spawn_file_actions_destroy(&actions)
        }

        var process: pid_t = 0
        let start = ContinuousClock.now
        guard posix_spawn(&process, toy, &actions, nil, argv, environment) == 0 else { fail("Couldn't launch \(toy).") }
        close(output[1])
        var byte: UInt8 = 0
        let firstOutput = read(output[0], &byte, 1) == 1 ? start.duration(to: .now) : .zero
        var rest = [UInt8](repeating: 0, count: 1 << 16)
        while read(output[0], &rest, rest.count) > 0 {}
        close(output[0])
        var status: Int32 = 0
        waitpid(process, &status, 0)
        return (status, firstOutput)
    }

    static func format(_ milliseconds: Double) -> String { milliseconds.formatted(.number.precision(.fractionLength(1))) }

    static func fail(_ message: String) -> Never {
        FileHandle.standardError.write(Data((message + "\n").utf8))
        exit(1)
    }
}
