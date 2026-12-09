import Foundation
import Starling
import ToyBoxClient
import ToyBoxKit

extension ToyApp {
    /// Runs `toy` full screen on the server at `address`, or the one it saved, and returns its exit status. A new
    /// address is checked before `toy` takes the terminal, so a server that doesn't answer says so in the shell.
    /// `noColor` draws without color, as `NO_COLOR` does.
    ///
    /// `toy` saves its server to its own defaults and sends from its own folder, unless `TOY_DATA` names a folder
    /// to keep them in instead, as the benchmarks and workflow tests do so they never touch yours. With no server
    /// saved and none named, it tries Toy Box on this Mac and saves the first that answers, so the first run asks
    /// nothing.
    public static func run(address: String?, reduceMotion: Bool, noColor: Bool) async -> Int32 {
        var environment = ProcessInfo.processInfo.environment
        if noColor { environment["NO_COLOR"] = "1" }
        let data = environment["TOY_DATA"].map { URL(filePath: $0, directoryHint: .isDirectory) }
        let defaults = data.flatMap { UserDefaults(suiteName: $0.appending(path: "defaults").path) } ?? .standard
        let outbox = data.map { ChannelOutbox(folder: $0.appending(path: "Sending")) } ?? ChannelOutbox()
        let triesThisMac = address == nil && ChannelServers.saved(in: defaults) == nil
        var landing: Task<Void, Never>?
        defer { landing?.cancel() }
        do {
            // The saved server needs no check before toy takes the terminal, so the terminal opens while the app is
            // made, and its probe's round trip to the terminal happens behind that work.
            try await ToyApp.run(environment: environment, reduceMotion: reduceMotion,
                                 opensEarly: address == nil && ChannelServers.saved(in: defaults) != nil) {
                let make = { (address: String?) in
                    try ToyApp(address: address, defaults: defaults, saves: true, outbox: outbox,
                               drafts: data?.appending(path: "Drafts", directoryHint: .isDirectory),
                               connectsAfterFirstFrame: true)
                }
                let app: ToyApp
                if triesThisMac {
                    let thisMac = environment["TOY_THIS_MAC"].map { $0.split(separator: " ").map(String.init) } ?? Self.thisMac
                    guard let found = await first(of: thisMac, make) else { throw NotStarted(errorDescription: noServer) }
                    app = found
                } else {
                    app = try make(address)
                    try await app.connect()
                }
                guard !app.servers.catalogs.isEmpty else { throw NotStarted(errorDescription: noServer) }
                landing = Task { await app.land() }
                return app
            }
        } catch {
            printError(error.localizedDescription)
            return 1
        }
        return 0
    }

    /// Why `toy` couldn't start, in the words it prints.
    private struct NotStarted: LocalizedError {
        let errorDescription: String?
    }

    /// Prints the channel list once the server `toy` connected through is live, and returns whether every
    /// server in it is. It proves `toy` against a server without a terminal, and ToyBench times it. It changes
    /// nothing: it opens the address for this run alone and sends nothing from `toy`'s outbox.
    public static func once(address: String?) async -> Bool {
        let app: ToyApp
        let folder = URL.temporaryDirectory.appending(path: "toy-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: folder) }
        do {
            app = try ToyApp(address: address, defaults: .standard, saves: false, outbox: ChannelOutbox(folder: folder))
        } catch {
            printError(error.localizedDescription)
            return false
        }
        guard !app.servers.catalogs.isEmpty else {
            printError(noServer)
            return false
        }
        await app.live(within: .seconds(10))
        print(app.printed(now: .now))
        return app.servers.shown.allSatisfy { $0.connection == .connected }
    }

    /// The status bar's total and its words, then each server's section, its groups and their rows,
    /// one to a line.
    func printed(now: Date) -> String {
        var lines = ["? \(StatusBar.Total(servers, open: openChannel).waiting) waiting · \(StatusBar.Summary(servers).words)"]
        for server in ChannelList.sections(servers, open: openChannel) {
            let connection = server.catalog.connection
            lines += ["", [server.name, connection.isFailing ? connection.word : nil, server.catalog.phase.message]
                .compactMap(\.self).joined(separator: " · ")]
            for group in server.groups ?? [] {
                lines.append("  " + group.kind.rawValue + (group.isOpen ? "" : " · \(group.count)"))
                for row in group.rows {
                    let attention = row.attention.map(Glyphs.mark) ?? " "
                    let working = row.working.isEmpty ? nil : row.working.map(\.name).formatted(.list(type: .and)) + " working"
                    let time = row.updatedAt.map { ChannelActivityTime.label(for: $0, now: now, calendar: calendar) }
                    lines.append("  \(attention) " + [row.channel.name, time, row.detail, working].compactMap(\.self)
                        .joined(separator: " · "))
                }
            }
        }
        return lines.joined(separator: "\n")
    }

    /// Toy Box on this Mac, which `toy` tries in turn when it has no server saved: the app's own server, then a
    /// development build's. `TOY_THIS_MAC` names other addresses in their place, separated by spaces, so a test proves
    /// the first run against a demo server and never reaches yours.
    static let thisMac = ["http://localhost:3000", "http://localhost:3100"]

    /// The app `make` makes on the first of `addresses` that answers as Toy Box, saved there, or nil when none does.
    /// Anything else on a port, such as another app's development server, falls through to the next, as does a port
    /// nothing listens on, which refuses at once.
    static func first(of addresses: [String], _ make: (String) throws -> ToyApp) async -> ToyApp? {
        for address in addresses {
            guard let app = try? make(address) else { continue }
            if (try? await app.connect()) != nil { return app }
        }
        return nil
    }

    private static let noServer = "toy has no server yet. Connect to one with toy <address>, such as toy \(thisMac[0])."
}

/// Writes a line to standard error, as `toy` says what went wrong in the shell.
public func printError(_ message: String) {
    FileHandle.standardError.write(Data((message + "\n").utf8))
}
