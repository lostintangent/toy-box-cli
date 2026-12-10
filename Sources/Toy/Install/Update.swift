import Darwin
import Foundation
import MachO
import Observation
import ToyBoxClient
import ToyBoxKit

extension ToyApp {
    /// `toy update`, which runs the install script that the build puts in this binary as an update of the binary: it
    /// puts the newest release in this binary's place when that's newer, or the tag `TOY_VERSION` names, and says
    /// what it did. It returns the script's exit status.
    public static func update() async -> Int32 {
        guard let process = Update.process() else {
            printError("This toy was built without its install script, so it can't update itself.")
            return 1
        }
        return await withCheckedContinuation { exited in
            process.terminationHandler = { exited.resume(returning: $0.terminationStatus) }
            do { try process.run() } catch { exited.resume(returning: 127) }
        }
    }
}

/// Check for Updates… from inside `toy`: the same check and download as `toy update`, in the background, and then a
/// restart into the new version on the same channel, with every draft written first. Nothing checks unless asked.
@Observable
@MainActor
final class Update {
    enum State: Equatable {
        case checking
        case updating(to: String)
        case upToDate
        /// The newer version is in this binary's place, and Restart starts it.
        case installed(String)
        /// Homebrew installed this toy, so it updates it.
        case homebrews
        /// It couldn't check, or couldn't update to the version it found.
        case failed(updating: String?)
        case restarting
        /// The new version couldn't start, so this one carries on.
        case restartFailed
    }

    /// Where Check for Updates… is, or nil before it's chosen or once what it said has had its time.
    private(set) var state: State?
    /// When what it says stops showing, for the states that show for a while.
    private(set) var until: Date?
    /// The channel the new version opens, the one you were on when you restarted.
    @ObservationIgnored private(set) var restartChannel: ChannelTarget?
    @ObservationIgnored private let now: () -> Date

    init(now: @escaping () -> Date) {
        self.now = now
    }

    /// What shows at `date`: the state, unless it's one that shows for a while and its time is up.
    func shown(at date: Date) -> State? {
        guard let until else { return state }
        return date < until ? state : nil
    }

    /// Runs the install script in the background, unless it's running or has installed an update already.
    func check() {
        switch state {
        case .checking?, .updating?, .installed?, .restarting?: return
        default: break
        }
        set(.checking)
        Task.detached {
            let ended = await Self.run { version in await MainActor.run { self.set(.updating(to: version)) } }
            await MainActor.run { self.set(ended) }
        }
    }

    /// Restarts into the installed update on `channel`, once every draft's waiting typing is written. The frame quits
    /// when it sees the state, and `run` starts the new version.
    func restart(on channel: ChannelTarget?) {
        guard case .installed? = state else { return }
        ComposerDraft.finishSaving()
        restartChannel = channel
        set(.restarting)
    }

    /// The new version couldn't start, so this one carries on and says so.
    func restartFailed() {
        set(.restartFailed)
    }

    /// Sets `state`, with how long it shows for those that show for a while.
    func set(_ state: State) {
        self.state = state
        let seconds: TimeInterval? = switch state {
        case .upToDate: 5
        case .homebrews, .failed, .restartFailed: 8
        default: nil
        }
        until = seconds.map { now().addingTimeInterval($0) }
    }

    /// The process that runs the install script this build carries as an update of this binary, or nil for a build
    /// without one.
    nonisolated static func process() -> Process? {
        var size: UInt = 0
        guard let section = getsectiondata(#dsohandle.assumingMemoryBound(to: mach_header_64.self), "__TEXT",
                                           "__install_sh", &size) else { return nil }
        let process = Process()
        process.executableURL = URL(filePath: "/bin/sh")
        process.arguments = ["-c", String(decoding: UnsafeBufferPointer(start: section, count: Int(size)), as: UTF8.self)]
        process.environment = ProcessInfo.processInfo.environment.merging(
            ["TOY_CURRENT": ToyApp.version, "TOY_INSTALL_DIR": binary.deletingLastPathComponent().path]) { $1 }
        return process
    }

    /// This binary, which an update replaces and a restart starts again.
    nonisolated static var binary: URL {
        (Bundle.main.executableURL ?? URL(filePath: CommandLine.arguments[0])).resolvingSymlinksInPath()
    }

    /// Runs the install script, its output kept from the terminal, and reads what it did from what it says, as
    /// `toy update` says it: that it's downloading a version, which `updating` hears, that toy is up to date, or that
    /// it updated toy, and on failure why.
    nonisolated private static func run(updating: @escaping @Sendable (String) async -> Void) async -> State {
        guard let process = process() else { return .failed(updating: nil) }
        let output = Pipe(), errors = Pipe()
        process.standardOutput = output
        process.standardError = errors
        process.standardInput = FileHandle.nullDevice
        do { try process.run() } catch { return .failed(updating: nil) }
        var lines: [String] = []
        do {
            for try await line in output.fileHandleForReading.bytes.lines {
                lines.append(line)
                if let version = downloading(line) { await updating(version) }
            }
        } catch {}
        let said = String(decoding: errors.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        process.waitUntilExit()
        return ended(saying: lines, status: process.terminationStatus, errors: said)
    }

    /// The version a line of the script's says it's downloading.
    nonisolated static func downloading(_ line: String) -> String? {
        line.firstMatch(of: /^Downloading toy (.+)…$/).map { String($0.1) }
    }

    /// What the script did, from the lines it wrote, its exit status and what it wrote as errors.
    nonisolated static func ended(saying lines: [String], status: Int32, errors: String) -> State {
        guard status == 0 else {
            return errors.contains("Homebrew") ? .homebrews : .failed(updating: lines.lazy.compactMap(downloading).last)
        }
        let installed = lines.lazy.compactMap { $0.firstMatch(of: /^Updated toy from .+ to (.+)\.$/).map { String($0.1) } }
        return installed.last.map { .installed($0) } ?? .upToDate
    }

    /// Starts the binary in this one's place with the same arguments, on `channel`, as `TOY_CHANNEL` asks. It returns
    /// only when it couldn't.
    static func exec(on channel: ChannelTarget?) {
        if let channel { setenv(ToyApp.channelVariable, channel.identifier, 1) } else { unsetenv(ToyApp.channelVariable) }
        let path = binary.path
        var arguments = ([path] + CommandLine.arguments.dropFirst()).map { strdup($0) }
        arguments.append(nil)
        execv(path, arguments)
    }
}
