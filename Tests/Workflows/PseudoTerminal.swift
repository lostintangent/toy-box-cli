import Foundation
import Starling
import StarlingTesting

/// `toy`, running full screen in a pseudo-terminal of the test's own, as a person runs it in a terminal. The
/// pseudo-terminal answers `toy`'s probe as a plain terminal with synchronized output does, which leaves `toy` on its
/// fallbacks for everything else, and reads what `toy` draws into a test terminal, frame by frame, so a test can press
/// keys and wait for what a person would see. `toy` keeps what it saves in a folder of the test's own.
///
/// Its state is only touched on its queue, where it reads and waits off the test's own threads.
final class PseudoTerminal: @unchecked Sendable {
    private let queue = DispatchQueue(label: "PseudoTerminal")
    private let terminal: Int32
    private let process: pid_t
    private let data: URL
    private var screen: TestTerminal
    private var exitStatus: Int32?
    /// What `toy` wrote since its last query was answered, for finding a query that two reads split.
    private var recent: [UInt8] = []

    /// Starts the `toy` the tests built, or the one in `TOY`, with `arguments` in a terminal of `size`.
    init(_ arguments: [String], size: Size = Size(columns: 140, rows: 40)) throws {
        let toy = try Self.toy()
        data = FileManager.default.temporaryDirectory.appending(path: "Workflows-\(UUID().uuidString)")
        var window = winsize(ws_row: UInt16(size.rows), ws_col: UInt16(size.columns), ws_xpixel: 0, ws_ypixel: 0)
        var terminal: Int32 = 0, device: Int32 = 0
        guard openpty(&terminal, &device, nil, nil, &window) == 0 else { throw Failure("Couldn't open a pseudo-terminal.") }
        defer { close(device) }

        // toy leads a session of its own whose controlling terminal is this one, as a shell would start it, so a
        // resize reaches it.
        var attributes = posix_spawnattr_t(bitPattern: 0)
        posix_spawnattr_init(&attributes)
        posix_spawnattr_setflags(&attributes, Int16(POSIX_SPAWN_SETSID))
        var actions = posix_spawn_file_actions_t(bitPattern: 0)
        posix_spawn_file_actions_init(&actions)
        posix_spawn_file_actions_addopen(&actions, STDIN_FILENO, ptsname(terminal), O_RDWR, 0)
        posix_spawn_file_actions_adddup2(&actions, STDIN_FILENO, STDOUT_FILENO)
        posix_spawn_file_actions_adddup2(&actions, STDIN_FILENO, STDERR_FILENO)
        posix_spawn_file_actions_addclose(&actions, terminal)
        posix_spawn_file_actions_addclose(&actions, device)
        var environment = ProcessInfo.processInfo.environment.filter { !["NO_COLOR", "COLORTERM"].contains($0.key) }
        environment["TERM"] = "xterm-256color"
        environment["TOY_DATA"] = data.path
        let argv = ([toy.path] + arguments).map { strdup($0) } + [nil]
        let envp = environment.map { strdup("\($0.key)=\($0.value)") } + [nil]
        defer {
            for pointer in argv + envp { free(pointer) }
            posix_spawn_file_actions_destroy(&actions)
            posix_spawnattr_destroy(&attributes)
        }
        var process: pid_t = 0
        let status = posix_spawn(&process, toy.path, &actions, &attributes, argv, envp)
        guard status == 0 else { throw Failure("Couldn't start \(toy.path): \(String(cString: strerror(status))).") }
        self.terminal = terminal
        self.process = process
        screen = TestTerminal(size: size)
    }

    deinit {
        if exitStatus == nil {
            kill(process, SIGKILL)
            waitpid(process, nil, 0)
        }
        close(terminal)
        try? FileManager.default.removeItem(at: data)
    }

    /// Waits until a whole frame shows what `condition` looks for, and returns the screen's text. It fails if `toy`
    /// exits or draws nothing that matches for a long while.
    @discardableResult
    func wait(for what: String, until condition: @escaping @Sendable (TestTerminal) -> Bool) async throws -> String {
        try await onQueue { [self] in
            let deadline = ContinuousClock.now.advanced(by: .seconds(15))
            while !(screen.isSynchronizing == false && condition(screen)) {
                guard exitStatus == nil else { throw Failure("toy exited before it showed \(what):\n\(screen.screen)") }
                guard ContinuousClock.now < deadline else { throw Failure("toy never showed \(what):\n\(screen.screen)") }
                readOnce()
            }
            return screen.screen
        }
    }

    /// Waits until the screen's text shows `text`.
    @discardableResult
    func wait(for text: String) async throws -> String {
        try await wait(for: "“\(text)”") { $0.screen.contains(text) }
    }

    /// Types keys as a person does.
    func press(_ keys: Keys...) async throws {
        try await onQueue { [self] in
            let bytes = Array(keys.map(\.bytes).joined().utf8)
            guard write(terminal, bytes, bytes.count) == bytes.count else { throw Failure("Couldn't type into toy.") }
        }
    }

    /// Presses ⌃C and returns `toy`'s exit status once it quits.
    func quit() async throws -> Int32 {
        try await press(.controlC)
        return try await onQueue { [self] in
            let deadline = ContinuousClock.now.advanced(by: .seconds(15))
            while exitStatus == nil {
                guard ContinuousClock.now < deadline else { throw Failure("toy didn't quit:\n\(screen.screen)") }
                readOnce()
            }
            return exitStatus ?? -1
        }
    }

    /// Reads what `toy` wrote within a moment, answering its probe, and notes when it exits.
    private func readOnce() {
        var poll = pollfd(fd: terminal, events: Int16(POLLIN), revents: 0)
        if Darwin.poll(&poll, 1, 20) > 0 {
            var buffer = [UInt8](repeating: 0, count: 1 << 16)
            let count = read(terminal, &buffer, buffer.count)
            if count > 0 {
                let bytes = buffer[..<count]
                screen.read(bytes)
                recent = Array((recent + bytes).suffix(64 + bytes.count))
                // DA1 ends the probe, so answering it is all a plain terminal does.
                if recent.contains(Self.deviceAttributes) {
                    _ = write(terminal, Self.probeReply, Self.probeReply.count)
                    recent.removeAll()
                }
            }
        }
        var status: Int32 = 0
        if exitStatus == nil, waitpid(process, &status, WNOHANG) == process { exitStatus = status }
    }

    private func onQueue<T: Sendable>(_ work: @escaping @Sendable () throws -> T) async throws -> T {
        try await withCheckedThrowingContinuation { continuation in
            queue.async { continuation.resume(with: Result(catching: work)) }
        }
    }

    /// The `toy` in `TOY`, or the one the tests built beside their bundle.
    private static func toy() throws -> URL {
        if let path = ProcessInfo.processInfo.environment["TOY"] { return URL(filePath: path) }
        let tests = Bundle(for: PseudoTerminal.self).bundleURL
        let toy = tests.deletingLastPathComponent().appending(path: "toy")
        guard FileManager.default.isExecutableFile(atPath: toy.path) else { throw Failure("There's no toy at \(toy.path).") }
        return toy
    }

    private static let deviceAttributes = Array("\u{1b}[c".utf8)
    /// Synchronized output, so the test terminal knows where each frame ends, then DA1.
    private static let probeReply = Array("\u{1b}[?2026;2$y\u{1b}[?62;22c".utf8)
}

/// Keys as a terminal without the kitty keyboard protocol sends them.
struct Keys: Sendable {
    let bytes: String

    static let enter = Keys(bytes: "\r")
    static let escape = Keys(bytes: "\u{1b}")
    static let up = Keys(bytes: "\u{1b}[A")
    static let down = Keys(bytes: "\u{1b}[B")
    static let altUp = Keys(bytes: "\u{1b}[1;3A")
    static let altDown = Keys(bytes: "\u{1b}[1;3B")
    static let controlC = Keys(bytes: "\u{03}")
    static func alt(_ character: Character) -> Keys { Keys(bytes: "\u{1b}\(character)") }
    static func text(_ text: String) -> Keys { Keys(bytes: text) }
}
