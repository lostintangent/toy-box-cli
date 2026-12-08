import Foundation
import Synchronization
import ToyBoxClient
import ToyBoxKit
@testable import Toy

/// Toy Box servers that answer in-process through `session`, each at a host a test makes with
/// `host(_:catalog:)`, so tests never reach a real server. A host without a server is one that
/// can't be reached. A server streams its catalog's snapshot and holds the stream open, or with no catalog, opens the
/// stream and never sends one, as a slow first load does.
nonisolated final class FakeServer: URLProtocol {
    private struct Answers {
        var server: ServerInfo?
        var catalog: ChannelCatalog?
    }

    private struct Snapshot: Encodable {
        let type = "snapshot"
        let catalog: ChannelCatalog
    }

    private static let hosts = Mutex<[String: Answers]>([:])

    static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [FakeServer.self]
        return URLSession(configuration: configuration)
    }()

    /// A new host's address, which answers as `server` with `catalog`, or never answers without a server.
    static func host(_ server: ServerInfo?, catalog: ChannelCatalog? = ChannelCatalog(lead: lead)) -> String {
        let host = "\(UUID().uuidString.lowercased()).test"
        hosts.withLock { $0[host] = Answers(server: server, catalog: catalog) }
        return "http://\(host)"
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
        case "/api/v1/server":
            respond("application/json", try! JSONEncoder().encode(server), finishes: true)
        case "/api/v1/channels":
            guard let catalog = answers.catalog else { return respond("text/event-stream", Data(), finishes: false) }
            let snapshot = try! JSONEncoder().encode(Snapshot(catalog: catalog))
            respond("text/event-stream", Data("data: ".utf8) + snapshot + Data("\n\n".utf8), finishes: false)
        default:
            client!.urlProtocol(self, didReceive: HTTPURLResponse(url: url, statusCode: 404, httpVersion: nil,
                                                                  headerFields: nil)!, cacheStoragePolicy: .notAllowed)
            client!.urlProtocolDidFinishLoading(self)
        }
    }

    override func stopLoading() {}

    private func respond(_ type: String, _ body: Data, finishes: Bool) {
        let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil,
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
                        saves: Bool = false, now: Date = .now) throws -> ToyApp {
        let folder = URL.temporaryDirectory.appending(path: "ToyTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        return try ToyApp(address: address, defaults: defaults, saves: saves, outbox: ChannelOutbox(folder: folder),
                          session: FakeServer.session, now: { now })
    }
}
