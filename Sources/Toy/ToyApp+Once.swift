import Foundation
import ToyBoxClient
import ToyBoxKit

extension ToyApp {
    /// Prints the channel list once the server `toy` connected through is live, and returns whether
    /// every server in it is. It proves `toy` against a server before anything draws, and ToyBench
    /// times it. Without `saves`, as `toy --once`, it changes nothing: it opens the address for this
    /// run alone and sends nothing from `toy`'s outbox.
    public static func once(address: String?, saves: Bool) async -> Bool {
        let app: ToyApp
        do {
            let outbox = saves ? ChannelOutbox()
                : ChannelOutbox(folder: .temporaryDirectory.appending(path: "toy-\(UUID().uuidString)", directoryHint: .isDirectory))
            app = try ToyApp(address: address, defaults: .standard, saves: saves, outbox: outbox)
            try await app.connect()
        } catch {
            printError(error.localizedDescription)
            return false
        }
        guard !app.servers.catalogs.isEmpty else {
            printError("toy has no server yet. Connect to one with toy <address>, such as toy \(FirstRun.address).")
            return false
        }
        await app.live(within: .seconds(10))
        print(app.printed(now: .now))
        return app.servers.shown.allSatisfy { Connection($0) == .live }
    }

    /// The top bar's totals, then each server's section, its groups and their rows, one to a line.
    func printed(now: Date) -> String {
        let totals = TopBar(servers, open: openChannel)
        var lines = ["? \(totals.waiting) waiting · \(totals.working) working"]
        for server in ChannelList(servers, open: openChannel).servers {
            let connection = switch server.connection {
            case .connecting: "connecting"
            case .live: "live"
            case .retrying(let reason): "retrying, \(reason)"
            case .failed(let reason): "can't connect, \(reason)"
            }
            let peer: String? = server.isPeer ? "peer" : nil
            lines += ["", [server.name, peer, connection].compactMap(\.self).joined(separator: " · ")]
            for group in server.groups ?? [] {
                lines.append("  " + group.kind.title + (group.isOpen ? "" : " · \(group.count)"))
                for row in group.rows {
                    let attention = switch row.attention {
                    case .waiting: "?"
                    case .finished: "✓"
                    case .unread: "•"
                    case nil: " "
                    }
                    let detail: String? = switch row.detail {
                    case .folder(let name): "⌂ \(name)"
                    case .purpose(let purpose): purpose
                    case nil: nil
                    }
                    let working = row.working.isEmpty ? nil : row.working.map(\.name).formatted(.list(type: .and)) + " working"
                    let time = row.updatedAt.map { ChannelActivityTime.label(for: $0, now: now) }
                    lines.append("  \(attention) " + [row.channel.name, time, detail, working].compactMap(\.self).joined(separator: " · "))
                }
            }
        }
        return lines.joined(separator: "\n")
    }
}

private func printError(_ message: String) {
    FileHandle.standardError.write(Data((message + "\n").utf8))
}
