import Foundation
import StarlingUpdate
import Synchronization
import ToyBoxClient
import ToyBoxKit
@testable import Toy

/// Toy Box servers that answer in-process through `session`, each at a host a test makes with
/// `host(_:catalog:)`, so tests never reach a real server. A host without a server is one that
/// can't be reached. A server streams its catalog's snapshot and holds the stream open, or with no catalog, opens the
/// stream and never sends one, as a slow first load does. A channel it holds streams its state's snapshot the same
/// way, has no history before it, or history that fails to load, and takes bookmarks. Every channel takes reads,
/// answering with how far it's read. It refuses the first
/// message posted to a channel and leaves later ones unanswered, so a test can show Not sent and Sending.
/// It makes a channel posted to it, which `created(on:)` counts, answers an edit to a channel's group with the channel
/// in that group, and notes how far each channel is read, which
/// `read(through:in:on:)` waits for. `send(_:revision:in:on:)` streams a new message to a
/// channel's open streams, and `update(_:on:)` a new catalog to the server's.
nonisolated final class FakeServer: URLProtocol {
    private struct Answers {
        var server: ServerInfo?
        var catalog: ChannelCatalog?
        var channels: [String: ChannelState]
        var historyFails = false
        /// Files it serves by their paths, such as a channel's image.
        var files: [String: Data] = [:]
        /// The channels a message has been posted to.
        var posted: Set<String> = []
        /// How many channels it has made.
        var created = 0
        /// How far each channel has been marked read, by its ID.
        var reads: [String: Int] = [:]
        /// Those waiting for a channel to be marked read through a sequence.
        var readers: [Reader] = []
    }

    private struct Reader {
        let id: UUID
        let channel: String
        let sequence: Int
        let continuation: CheckedContinuation<Void, Never>
    }

    private struct Snapshot: Encodable {
        let type = "snapshot"
        let catalog: ChannelCatalog
    }

    private struct ChannelSnapshot: Encodable {
        let type = "snapshot"
        let revision: Int
        let state: ChannelState
    }

    private struct MessageEvent: Encodable {
        let type = "message"
        let revision: Int
        let message: ChannelMessage
    }

    private struct ReadEvent: Encodable {
        let type = "read"
        let revision: Int
        let seenThrough: Int
    }

    private static let hosts = Mutex<[String: Answers]>([:])
    /// Each channel's open streams, by its host and ID.
    nonisolated(unsafe) private static var streams: [String: [FakeServer]] = [:]
    private static let streamsLock = Mutex(())

    /// Streams `message` to the channel's open streams, as a server does when it arrives.
    static func send(_ message: ChannelMessage, revision: Int, in channel: String, on address: String) {
        let event = try! JSONEncoder().encode(MessageEvent(revision: revision, message: message))
        let open = streamsLock.withLock { _ in streams["\(URL(string: address)!.host!)/\(channel)"] ?? [] }
        for stream in open {
            stream.client?.urlProtocol(stream, didLoad: Data("data: ".utf8) + event + Data("\n\n".utf8))
        }
    }

    /// Streams that a channel is read through `sequence` to its open streams, as a server does when any client reads it.
    static func read(_ sequence: Int, revision: Int, in channel: String, on address: String) {
        let event = try! JSONEncoder().encode(ReadEvent(revision: revision, seenThrough: sequence))
        let open = streamsLock.withLock { _ in streams["\(URL(string: address)!.host!)/\(channel)"] ?? [] }
        for stream in open {
            stream.client?.urlProtocol(stream, didLoad: Data("data: ".utf8) + event + Data("\n\n".utf8))
        }
    }

    /// Serves `files` by their paths from the server at an address, from now on.
    static func serve(_ files: [String: Data], on address: String) {
        hosts.withLock { $0[URL(string: address)!.host!]?.files.merge(files) { $1 } }
    }

    /// Streams `catalog` to the server's open catalog streams and answers with it from now on, as a server does when
    /// its channels change.
    static func update(_ catalog: ChannelCatalog, on address: String) {
        let host = URL(string: address)!.host!
        hosts.withLock { $0[host]?.catalog = catalog }
        let snapshot = try! JSONEncoder().encode(Snapshot(catalog: catalog))
        let open = streamsLock.withLock { _ in streams[host] ?? [] }
        for stream in open {
            stream.client?.urlProtocol(stream, didLoad: Data("data: ".utf8) + snapshot + Data("\n\n".utf8))
        }
    }

    static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [FakeServer.self]
        return URLSession(configuration: configuration)
    }()

    /// A new host's address, which answers as `server` with `catalog`, or never answers without a server.
    static func host(_ server: ServerInfo?, catalog: ChannelCatalog? = ChannelCatalog(lead: lead),
                     channels: [ChannelState] = [], historyFails: Bool = false, files: [String: Data] = [:]) -> String {
        let host = "\(UUID().uuidString.lowercased()).test"
        let channels = Dictionary(channels.map { ($0.channel.id, $0) }, uniquingKeysWith: { first, _ in first })
        hosts.withLock {
            $0[host] = Answers(server: server, catalog: catalog, channels: channels, historyFails: historyFails, files: files)
        }
        return "http://\(host)"
    }

    /// How many channels the server at an address has made.
    static func created(on address: String) -> Int {
        hosts.withLock { $0[URL(string: address)!.host!]?.created ?? 0 }
    }

    /// Waits until the server at an address has marked `channel` read through `sequence` or past it, and returns
    /// whether it has, which it hasn't if the test ran out of time first.
    static func read(through sequence: Int, in channel: String, on address: String) async -> Bool {
        let host = URL(string: address)!.host!
        let reader = UUID()
        await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                hosts.withLock {
                    if $0[host]?.reads[channel] ?? 0 >= sequence || Task.isCancelled { return continuation.resume() }
                    $0[host]?.readers.append(Reader(id: reader, channel: channel, sequence: sequence,
                                                    continuation: continuation))
                }
            }
        } onCancel: {
            let waiting = hosts.withLock { hosts -> Reader? in
                guard let index = hosts[host]?.readers.firstIndex(where: { $0.id == reader }) else { return nil }
                return hosts[host]?.readers.remove(at: index)
            }
            waiting?.continuation.resume()
        }
        return hosts.withLock { $0[host]?.reads[channel] ?? 0 >= sequence }
    }

    /// The server at an address stops answering.
    static func stop(_ address: String) {
        hosts.withLock { $0[URL(string: address)!.host!]?.server = nil }
    }

    static let lead = ChannelLeadProfile(name: "Lead", role: "Leads", avatar: AgentAvatar(mark: "M4 4h16", color: "#6d28d9"))

    static func server(named name: String, peers: [String] = []) -> ServerInfo {
        ServerInfo(id: name, name: name, accentColor: "#facc15",
                   release: ServerRelease(version: "1.0.0", installedVersion: nil), peers: peers)
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let url = request.url!
        guard let answers = Self.hosts.withLock({ $0[url.host ?? ""] }), let server = answers.server else {
            return client!.urlProtocol(self, didFailWithError: URLError(.cannotConnectToHost))
        }
        switch url.path {
        case let path where answers.files[path] != nil:
            respond("image/png", answers.files[path]!, finishes: true)
        case "/api/v1/server":
            respond("application/json", try! JSONEncoder().encode(server), finishes: true)
        case "/api/v1/channels" where request.httpMethod == "POST":
            // A new channel takes its name from what's sent, and its ID from its name.
            struct Sent: Decodable { let name: String }
            let name = request.httpBodyStream.map(Self.read).flatMap { try? JSONDecoder().decode(Sent.self, from: $0) }?.name
                ?? "New channel"
            Self.hosts.withLock { $0[url.host ?? ""]?.created += 1 }
            let channel = Channel(id: name.lowercased().replacingOccurrences(of: " ", with: "-"), name: name,
                                  model: ModelConfiguration(provider: "copilot", name: "claude-opus-5.5"),
                                  updatedAt: "2026-12-08T20:00:00Z")
            respond("application/json", try! JSONEncoder().encode(channel), finishes: true)
        case "/api/v1/channels":
            guard let catalog = answers.catalog else { return respond("text/event-stream", Data(), finishes: false) }
            let snapshot = try! JSONEncoder().encode(Snapshot(catalog: catalog))
            respond("text/event-stream", Data("data: ".utf8) + snapshot + Data("\n\n".utf8), finishes: false)
            Self.streamsLock.withLock { _ in Self.streams[url.host ?? "", default: []].append(self) }
        case let path where path.hasPrefix("/api/v1/channels/"):
            let parts = path.split(separator: "/").map(String.init)
            // A channel in the catalog without a state of its own takes reads, edits and messages, but doesn't stream.
            let listed = answers.catalog?.channels.first { parts.count >= 4 && $0.id == parts[3] }
            let state = parts.count >= 4 ? answers.channels[parts[3]] : nil
            guard parts.count >= 4, state != nil || listed != nil else { return notFound() }
            switch parts.dropFirst(4).first {
            case nil where request.httpMethod == "PATCH":
                // Pinning and archiving, which send the channel's group, or null for none.
                let sent = request.httpBodyStream.map(Self.read)
                    .flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
                guard var channel = listed else { return notFound() }
                channel.group = (sent?["group"] as? String).flatMap(Channel.Group.init(rawValue:))
                respond("application/json", try! JSONEncoder().encode(channel), finishes: true)
            case nil:
                guard let state else { return notFound() }
                let snapshot = try! JSONEncoder().encode(ChannelSnapshot(revision: state.revision, state: state))
                respond("text/event-stream", Data("data: ".utf8) + snapshot + Data("\n\n".utf8), finishes: false)
                Self.streamsLock.withLock { _ in Self.streams["\(url.host ?? "")/\(parts[3])", default: []].append(self) }
            case "messages" where request.httpMethod == "POST":
                let isFirst = Self.hosts.withLock { $0[url.host ?? ""]?.posted.insert(parts[3]).inserted ?? false }
                if isFirst { respond("application/json", Data(#"{"error":"Refused"}"#.utf8), status: 400, finishes: true) }
            case "messages" where answers.historyFails:
                respond("application/json", Data(#"{"error":"Unavailable"}"#.utf8), status: 500, finishes: true)
            case "messages":
                respond("application/json", Data(#"{"revision":\#(state?.revision ?? 0),"messages":[]}"#.utf8), finishes: true)
            case "read":
                struct Read: Decodable { let sequence: Int }
                let sequence = request.httpBodyStream.map(Self.read)
                    .flatMap({ try? JSONDecoder().decode(Read.self, from: $0) })?.sequence
                let (seen, reached) = Self.hosts.withLock { hosts -> (Int, [Reader]) in
                    guard var answers = hosts[url.host ?? ""] else { return (0, []) }
                    let seen = max(answers.reads[parts[3]] ?? 0, sequence ?? 0)
                    answers.reads[parts[3]] = seen
                    let reached = answers.readers.filter { $0.channel == parts[3] && $0.sequence <= seen }
                    answers.readers.removeAll { $0.channel == parts[3] && $0.sequence <= seen }
                    hosts[url.host ?? ""] = answers
                    return (seen, reached)
                }
                for reader in reached { reader.continuation.resume() }
                respond("application/json", Data(#"{"seenThrough":\#(seen)}"#.utf8), finishes: true)
            case "bookmarks":
                respond("application/json", Data(), finishes: true)
            default: notFound()
            }
        default:
            notFound()
        }
    }

    private static func read(_ stream: InputStream) -> Data {
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        stream.open()
        defer { stream.close() }
        while stream.hasBytesAvailable {
            let count = stream.read(&buffer, maxLength: buffer.count)
            guard count > 0 else { break }
            data.append(buffer, count: count)
        }
        return data
    }

    private func notFound() {
        client!.urlProtocol(self, didReceive: HTTPURLResponse(url: request.url!, statusCode: 404, httpVersion: nil,
                                                              headerFields: nil)!, cacheStoragePolicy: .notAllowed)
        client!.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {
        Self.streamsLock.withLock { _ in
            for key in Self.streams.keys { Self.streams[key]?.removeAll { $0 === self } }
        }
    }

    private func respond(_ type: String, _ body: Data, status: Int = 200, finishes: Bool) {
        let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil,
                                       headerFields: ["Content-Type": type])!
        client!.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client!.urlProtocol(self, didLoad: body)
        if finishes { client!.urlProtocolDidFinishLoading(self) }
    }
}

extension ToyApp {
    /// An app on the fake servers, which saves to `defaults` and sends from a folder of its own, so a
    /// test never touches toy's or the Mac app's.
    static func scratch(_ address: String?, defaults: UserDefaults = UserDefaults(suiteName: "/dev/null")!,
                        saves: Bool = false, now: Date = .now, calendar: Calendar = Studio.calendar,
                        folder: URL = .temporaryDirectory.appending(path: "ToyTests-\(UUID().uuidString)",
                                                                    directoryHint: .isDirectory),
                        update: Updater.State = .idle) throws -> ToyApp {
        // The outbox dates what it sends by the test's time too.
        return try ToyApp(address: address, defaults: defaults, saves: saves, outbox: ChannelOutbox(folder: folder, now: { now }),
                          session: FakeServer.session, now: { now }, calendar: calendar,
                          drafts: folder.appending(path: "Drafts", directoryHint: .isDirectory),
                          updater: Updater("lostintangent/toy-box-cli", name: "toy", version: "0.1.8", state: update))
    }
}
