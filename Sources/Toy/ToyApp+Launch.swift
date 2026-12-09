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
    /// to keep them in instead, as the benchmarks and workflow tests do so they never touch yours.
    public static func run(address: String?, reduceMotion: Bool, noColor: Bool) async -> Int32 {
        var environment = Terminal.environment
        if noColor { environment["NO_COLOR"] = "1" }
        let data = ProcessInfo.processInfo.environment["TOY_DATA"].map { URL(filePath: $0, directoryHint: .isDirectory) }
        let defaults = data.flatMap { UserDefaults(suiteName: $0.appending(path: "defaults").path) } ?? .standard
        // The saved server needs no check before toy takes the terminal, so the terminal opens off the main actor
        // while the app is made, and its probe's round trip to the terminal happens behind that work.
        let opening = address == nil && ChannelServers.saved(in: defaults) != nil
            ? Task.detached { [environment] in try await Terminal.open(environment: environment) } : nil
        let outbox = data.map { ChannelOutbox(folder: $0.appending(path: "Sending")) } ?? ChannelOutbox()
        let app: ToyApp
        do {
            app = try ToyApp(address: address, defaults: defaults, saves: true, outbox: outbox,
                             drafts: data?.appending(path: "Drafts", directoryHint: .isDirectory))
            try await app.connect()
        } catch {
            try? await opening?.value.close()
            printError(error.localizedDescription)
            return 1
        }
        guard !app.servers.catalogs.isEmpty else {
            try? await opening?.value.close()
            printError(noServer)
            return 1
        }
        let landing = Task { await app.land() }
        defer { landing.cancel() }
        do {
            if let opening {
                await app.run(on: try await opening.value, reduceMotion: reduceMotion)
            } else {
                try await app.run(environment: environment, reduceMotion: reduceMotion)
            }
        } catch {
            printError(error.localizedDescription)
            return 1
        }
        return 0
    }

    /// Prints the channel list once the server `toy` connected through is live, and returns whether every
    /// server in it is. It proves `toy` against a server without a terminal, and ToyBench times it. It changes
    /// nothing: it opens the address for this run alone and sends nothing from `toy`'s outbox.
    public static func once(address: String?) async -> Bool {
        let app: ToyApp
        do {
            let outbox = ChannelOutbox(folder: .temporaryDirectory.appending(path: "toy-\(UUID().uuidString)",
                                                                             directoryHint: .isDirectory))
            app = try ToyApp(address: address, defaults: .standard, saves: false, outbox: outbox)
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

    /// The top bar's totals and the status bar's words, then each server's section, its groups and their rows,
    /// one to a line.
    func printed(now: Date) -> String {
        let totals = TopBar.Totals(servers, open: openChannel)
        var lines = ["? \(totals.waiting) waiting · \(totals.working) working · \(StatusBar.Summary(servers).words)"]
        for server in ChannelList.sections(servers, open: openChannel) {
            let connection: String? = switch server.catalog.connection {
            case .connected, .connecting: nil
            case .reconnecting: "Reconnecting…"
            case .cannotConnect: "Can't connect"
            }
            lines += ["", [server.name, connection, server.catalog.phase.message].compactMap(\.self).joined(separator: " · ")]
            for group in server.groups ?? [] {
                lines.append("  " + group.kind.title + (group.isOpen ? "" : " · \(group.count)"))
                for row in group.rows {
                    let attention = switch row.attention {
                    case .waiting: "?"
                    case .finished: "✓"
                    case .unread: "•"
                    case nil: " "
                    }
                    let working = row.working.isEmpty ? nil : row.working.map(\.name).formatted(.list(type: .and)) + " working"
                    let time = row.updatedAt.map { ChannelActivityTime.label(for: $0, now: now, calendar: calendar) }
                    lines.append("  \(attention) " + [row.channel.name, time, row.detail, working].compactMap(\.self)
                        .joined(separator: " · "))
                }
            }
        }
        return lines.joined(separator: "\n")
    }

    private static let noServer = "toy has no server yet. Connect to one with toy <address>, such as toy \(FirstRun.address)."
}

private func printError(_ message: String) {
    FileHandle.standardError.write(Data((message + "\n").utf8))
}
