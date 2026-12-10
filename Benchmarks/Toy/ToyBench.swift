import Foundation

/// ToyBench measures `toy` as a person meets it, by launching the release binary in `TOY` against a
/// Toy Box server: the one in `TOY_SERVER`, which `scripts/bench.sh` starts from toy-box-apple's benchmark
/// fixture, or else the fixture on its own port (`bun run demo:perf` there, with `--server`), whose routes
/// change what the server holds. Full screen, `toy` runs in a pseudo-terminal of the bench's own and keeps
/// what it saves in a folder of the run's own.
///
///     ToyBench [--report FILE] [--server ADDRESS] [--runs N]
@main
struct ToyBench {
    /// A launch timed until it drew or wrote what was waited for, on the wall clock and in the CPU time `toy` spent.
    struct Run {
        let status: Int32
        let wall: Duration
        let cpu: Duration
    }

    struct Measurement: Encodable {
        /// The clock a measurement's bar judges: for a launch, the CPU time `toy` spent, since the shared Mac's load
        /// counts against the wall clock, for an event, the wall clock a person waits, and for a wheel notch, the
        /// instructions `toy` retires, since its time depends on the core macOS runs it on.
        enum Clock: String, Encodable {
            case cpu, wall, instructions
        }

        let name: String
        var unit = "ms"
        /// The clock a time's bar judges.
        var judges: Clock?
        /// The median on the clock the bar judges, or what was measured.
        let value: Double
        /// A time's median and slowest on the wall clock, which a person waits.
        var wall: Double?
        var slowestWall: Double?
        var runs: Int?
        let bar: Double?
    }

    static func main() async throws {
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
            fail("ToyBench needs a Toy Box server at \(server), such as toy-box-apple's benchmark fixture: "
                + "bun run demo:perf.")
        }

        // toy keeps the server it saves in a folder of the run's own, never the person's.
        let data = FileManager.default.temporaryDirectory.appending(path: "ToyBench-\(UUID().uuidString)").path
        defer { try? FileManager.default.removeItem(atPath: data) }
        var measurements = [
            // Launching to its version is the floor under the first frame: loading the binary and every framework
            // it links.
            measure("Launch to toy's first output", bar: nil, runs: runs) { launch(toy, ["--version"]) },
            measure("Launch to the first frame", bar: 30, runs: runs) { firstFrame(toy, [server], data: data) },
            measure("Launch to a live channel list", bar: 150, runs: runs) { launch(toy, ["--once", server]) },
        ]
        measurements += try await openChannel(toy, server: server, data: data, runs: runs)
        measurements += try await typing(toy, server: server, data: data, keys: max(100, runs * 4))
        measurements += try await atRest(toy, server: server, data: data)
        measurements += try await memory(toy, server: server, data: data)
        measurements += try await dayOfUse(toy, server: server, data: data)
        for measurement in measurements {
            guard let wall = measurement.wall, let slowest = measurement.slowestWall else {
                print("\(measurement.name): \(format(measurement.value)) \(measurement.unit)")
                continue
            }
            let judged = switch measurement.judges {
            case .cpu: "\(format(measurement.value)) ms of CPU, "
            case .instructions: "\(format(measurement.value)) \(measurement.unit) at the most, "
            default: ""
            }
            print("\(measurement.name): \(judged)\(format(wall)) ms on the wall clock, "
                + "\(format(slowest)) ms at the slowest")
        }
        if let report {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            try encoder.encode(["measurements": measurements]).write(to: URL(filePath: report))
        }
    }

    /// Launches `toy` a few times to warm the caches, then `runs` times.
    static func measure(_ name: String, bar: Double?, runs: Int, _ launch: () -> Run) -> Measurement {
        for _ in 0..<3 { _ = launch() }
        let times = (0..<runs).map { _ in
            let run = launch()
            if run.status != 0 { fail("\(name) failed, with a wait status of \(run.status).") }
            return (wall: run.wall / .milliseconds(1), cpu: run.cpu / .milliseconds(1))
        }
        let walls = times.map(\.wall).sorted(), cpus = times.map(\.cpu).sorted()
        return Measurement(name: name, judges: .cpu, value: cpus[runs / 2], wall: walls[runs / 2],
                           slowestWall: walls.last ?? 0, runs: runs, bar: bar)
    }

    /// The CPU time a process has spent so far, in user and system time together.
    static func cpuTime(of process: pid_t) -> Duration {
        guard let usage = usage(of: process) else { return .zero }
        // The counts are in Mach's ticks.
        var timebase = mach_timebase_info_data_t()
        mach_timebase_info(&timebase)
        let ticks = usage.ri_user_time + usage.ri_system_time
        return .nanoseconds(Int64(ticks * UInt64(timebase.numer) / UInt64(timebase.denom)))
    }

    /// The memory a process holds, as Activity Monitor counts it, in megabytes.
    static func footprint(of process: pid_t) -> Double {
        Double(usage(of: process)?.ri_phys_footprint ?? 0) / 1_000_000
    }

    /// The most memory a process has held since it started, as Activity Monitor counts it, in megabytes.
    static func peakFootprint(of process: pid_t) -> Double {
        Double(usage(of: process)?.ri_lifetime_max_phys_footprint ?? 0) / 1_000_000
    }

    /// The instructions a process has retired so far, on any core. Unlike its CPU time, the count doesn't depend on
    /// whether macOS ran it on a performance core or an efficiency core, where the same work takes about four times
    /// as long.
    static func instructions(of process: pid_t) -> UInt64 {
        usage(of: process)?.ri_instructions ?? 0
    }

    private static func usage(of process: pid_t) -> rusage_info_v6? {
        var usage = rusage_info_v6()
        let result = withUnsafeMutablePointer(to: &usage) {
            $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(process, RUSAGE_INFO_V6, $0) }
        }
        return result == 0 ? usage : nil
    }

    /// Runs `toy` to its end, timing from the moment it's spawned to the first byte it writes, and returns its wait
    /// status, which is 0 only when it exits successfully.
    static func launch(_ toy: String, _ arguments: [String]) -> Run {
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
        let wrote = read(output[0], &byte, 1) == 1
        let firstOutput = wrote ? start.duration(to: .now) : .zero
        let cpu = wrote ? cpuTime(of: process) : .zero
        var rest = [UInt8](repeating: 0, count: 1 << 16)
        while read(output[0], &rest, rest.count) > 0 {}
        close(output[0])
        var status: Int32 = 0
        waitpid(process, &status, 0)
        return Run(status: status, wall: firstOutput, cpu: cpu)
    }

    /// Runs `toy` full screen in a pseudo-terminal that answers its probe at once, as a terminal does, timing from
    /// the moment it's spawned to the first frame that draws the channel list's heading. Then it presses ⌃C, and the
    /// wait status is 0 only when `toy` quits cleanly.
    static func firstFrame(_ toy: String, _ arguments: [String], data: String) -> Run {
        var terminal: Int32 = 0, device: Int32 = 0
        var size = winsize(ws_row: 40, ws_col: 140, ws_xpixel: 0, ws_ypixel: 0)
        guard openpty(&terminal, &device, nil, nil, &size) == 0 else { fail("Couldn't open a pseudo-terminal.") }
        var actions = posix_spawn_file_actions_t(bitPattern: 0)
        posix_spawn_file_actions_init(&actions)
        for descriptor in [STDIN_FILENO, STDOUT_FILENO, STDERR_FILENO] {
            posix_spawn_file_actions_adddup2(&actions, device, descriptor)
        }
        posix_spawn_file_actions_addclose(&actions, terminal)
        posix_spawn_file_actions_addclose(&actions, device)
        var environment = ProcessInfo.processInfo.environment
        (environment["TOY_DATA"], environment["TERM"], environment["COLORTERM"]) = (data, "xterm-256color", "truecolor")
        let argv = ([toy] + arguments).map { strdup($0) } + [nil]
        let envp = environment.map { strdup("\($0.key)=\($0.value)") } + [nil]
        defer {
            for pointer in argv + envp { free(pointer) }
            posix_spawn_file_actions_destroy(&actions)
        }

        var process: pid_t = 0
        let start = ContinuousClock.now
        guard posix_spawn(&process, toy, &actions, nil, argv, envp) == 0 else { fail("Couldn't launch \(toy).") }
        close(device)
        var seen: [UInt8] = []
        var answered = false
        var firstFrame: Duration?
        var cpu = Duration.zero
        var buffer = [UInt8](repeating: 0, count: 1 << 16)
        let deadline = start.advanced(by: .seconds(10))
        while ContinuousClock.now < deadline {
            var poll = pollfd(fd: terminal, events: Int16(POLLIN), revents: 0)
            guard Darwin.poll(&poll, 1, 50) >= 0 else { break }
            guard poll.revents != 0 else { continue }
            let count = read(terminal, &buffer, buffer.count)
            guard count > 0 else { break }
            seen += buffer[..<count]
            // DA1 ends the probe, so answering it is all a terminal has to do for the probe to finish.
            if !answered, seen.contains(Self.deviceAttributes) {
                answered = true
                _ = write(terminal, Self.deviceAttributesReply, Self.deviceAttributesReply.count)
            }
            if firstFrame == nil, seen.contains(Self.heading) {
                firstFrame = start.duration(to: .now)
                cpu = cpuTime(of: process)
                _ = write(terminal, [0x03], 1)
            }
        }
        close(terminal)
        var status: Int32 = 0
        waitpid(process, &status, 0)
        guard let firstFrame else { return Run(status: -1, wall: .zero, cpu: .zero) }
        return Run(status: status, wall: firstFrame, cpu: cpu)
    }

    static let deviceAttributes = Array("\u{1b}[c".utf8)
    static let deviceAttributesReply = Array("\u{1b}[?62;22c".utf8)
    static let heading = Array("filter".utf8)

    static func format(_ value: Double) -> String { value.formatted(.number.precision(.fractionLength(value < 1 ? 2 : 1))) }

    static func fail(_ message: String) -> Never {
        FileHandle.standardError.write(Data((message + "\n").utf8))
        exit(1)
    }
}
