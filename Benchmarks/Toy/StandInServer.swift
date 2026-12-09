import Foundation
import Network
import Synchronization
import ToyBoxKit

/// A Toy Box server the bench serves itself, for what the benchmark fixture doesn't: a server of many quiet channels.
/// It answers `/api/v1/server` with its name and its peers, which `toy` connects to as well, and streams
/// `/api/v1/channels` as one snapshot that never changes. That's all `toy` asks of a server whose channels stay closed.
final class StandInServer: Sendable {
    let address: String
    private let listener: NWListener

    init(named name: String, channels count: Int, peers: [String]) async throws {
        let info = try JSONEncoder().encode(ServerInfo(
            id: "bench-\(name)", name: name, accentColor: "#0e7490",
            release: ServerRelease(version: "1.0.0", installedVersion: nil), peers: peers))
        let snapshot = try JSONEncoder().encode(Snapshot(catalog: Self.catalog(named: name, channels: count)))
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
        listener = try NWListener(using: parameters)
        let queue = DispatchQueue(label: "ToyBench.StandInServer.\(name)")
        listener.newConnectionHandler = { connection in
            connection.start(queue: queue)
            Self.serve(connection, info: info, snapshot: Data("data: ".utf8) + snapshot + Data("\n\n".utf8))
        }
        let listener = listener
        let port = await withCheckedContinuation { (continuation: CheckedContinuation<UInt16?, Never>) in
            let resumed = Mutex(false)
            listener.stateUpdateHandler = { state in
                let port: UInt16?? = switch state {
                case .ready: .some(listener.port?.rawValue)
                case .failed, .cancelled: .some(nil)
                default: nil
                }
                guard let port, !resumed.withLock({ defer { $0 = true }; return $0 }) else { return }
                continuation.resume(returning: port)
            }
            listener.start(queue: queue)
        }
        guard let port else { ToyBench.fail("The stand-in server \(name) couldn't listen on loopback.") }
        address = "http://127.0.0.1:\(port)"
    }

    deinit { listener.cancel() }

    private struct Snapshot: Encodable {
        let type = "snapshot"
        let catalog: ChannelCatalog
    }

    /// `count` channels nobody works in, read through, each with a purpose and a mark, as a long-lived server holds.
    private static func catalog(named name: String, channels count: Int) -> ChannelCatalog {
        let lead = ChannelLeadProfile(name: "Lead", role: "Leads", avatar: AgentAvatar(mark: "M4 4h16", color: "#6d28d9"))
        let colors = ["#6d4ee6", "#d9822b", "#0d9488", "#db2777", "#2563eb", "#ea580c"]
        let channels = (1...count).map { index in
            Channel(id: "\(name)-\(index)", name: "\(name.capitalized) \(index)",
                    purpose: "A quiet channel that \(name) keeps for the bench",
                    avatar: .mark(AgentAvatar(mark: "M4 4h16", color: colors[index % colors.count], ink: "#ffffff")),
                    model: ModelConfiguration(provider: "codex", name: "gpt-5.5"),
                    latestSequence: 40, seenThrough: 40,
                    updatedAt: Date(timeIntervalSinceNow: -Double(index) * 3_600).formatted(.iso8601))
        }
        return ChannelCatalog(lead: lead, channels: channels)
    }

    /// Reads a request's head, then answers it: the server's info, or the catalog's stream, which stays open, or 404.
    private static func serve(_ connection: NWConnection, info: Data, snapshot: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 1 << 16) { data, _, _, error in
            guard error == nil, let data, let head = String(data: data, encoding: .utf8),
                  let line = head.split(separator: "\r\n").first else { return connection.cancel() }
            let path = line.split(separator: " ").dropFirst().first.map(String.init)?.split(separator: "?").first
            switch path {
            case "/api/v1/server":
                respond(connection, status: "200 OK", type: "application/json", body: info, closes: true)
            case "/api/v1/channels":
                respond(connection, status: "200 OK", type: "text/event-stream", body: snapshot, closes: false)
            default:
                respond(connection, status: "404 Not Found", type: "application/json", body: Data("{}".utf8), closes: true)
            }
        }
    }

    private static func respond(_ connection: NWConnection, status: String, type: String, body: Data, closes: Bool) {
        let length = closes ? "Content-Length: \(body.count)\r\nConnection: close\r\n" : "Cache-Control: no-cache\r\n"
        let head = Data("HTTP/1.1 \(status)\r\nContent-Type: \(type)\r\n\(length)\r\n".utf8)
        connection.send(content: head + body, completion: .contentProcessed { _ in
            if closes { connection.cancel() }
        })
    }
}
