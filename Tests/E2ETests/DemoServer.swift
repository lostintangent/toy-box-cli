import Foundation
import StarlingTesting

/// A fresh copy of one of toy-box-apple's demo servers for one test, so no test shares another's channels or reaches a
/// real server. It runs from the toy-box-apple checkout `toy` built against, on a free port, and stops when the test
/// lets it go. It takes bun.
final class DemoServer {
    /// The demo servers toy-box-apple keeps.
    enum Fixture: String {
        /// `bun run demo`: the studio demo, whose Studio demo channel waits on you.
        case demo = "index.ts"
        /// `bun run demo:history`: History demo, with 480 messages in pages of 100, seen through 450, and the newest
        /// a request.
        case history = "history.ts"
    }

    let address: String
    private let process: Process

    /// With `fillsInboxes`, the studio demo's channels have messages for you, as `TOY_BOX_DEMO_INBOX=1` fills them:
    /// Studio demo has two requests open, and Release checklist five updates you haven't read.
    init(_ fixture: Fixture = .demo, fillsInboxes: Bool = false) async throws {
        let checkout = try Self.checkout()
        let port = try Self.freePort()
        let process = Process()
        process.executableURL = URL(filePath: "/usr/bin/env")
        process.arguments = ["bun", checkout.appending(path: "scripts/demo-server/\(fixture.rawValue)").path]
        process.environment = ProcessInfo.processInfo.environment
            .merging(["TOY_BOX_DEMO_PORT": "\(port)"].merging(fillsInboxes ? ["TOY_BOX_DEMO_INBOX": "1"] : [:]) { $1 }) { $1 }
        let output = Pipe()
        process.standardOutput = output
        process.standardError = output
        try process.run()
        self.process = process
        address = "http://127.0.0.1:\(port)"

        // The server says where it listens once it does.
        var printed: [String] = []
        for try await line in output.fileHandleForReading.bytes.lines {
            if line.contains(address) { return }
            printed.append(line)
        }
        throw PseudoTerminal.Failure("The demo server stopped before it listened: \(printed.joined(separator: "\n"))")
    }

    /// A message the server holds, with its text, which a system message has none of.
    struct Message: Decodable {
        let content: String?

        init(from decoder: any Decoder) throws {
            content = try? decoder.container(keyedBy: CodingKeys.self).decode(String.self, forKey: .content)
        }

        private enum CodingKeys: CodingKey { case content }
    }

    /// Waits until the newest message the server holds in a channel reads `content`, as when `toy`'s send arrives.
    func waitForMessage(_ content: String, in channel: String) async throws {
        struct Page: Decodable { let messages: [Message] }
        let url = URL(string: "\(address)/api/v1/channels/\(channel)/messages?before=\(Int32.max)")!
        let deadline = ContinuousClock.now.advanced(by: .seconds(15))
        var newest: String?
        while ContinuousClock.now < deadline {
            let page = try JSONDecoder().decode(Page.self, from: try await URLSession.shared.data(from: url).0)
            newest = page.messages.last?.content
            if newest == content { return }
            try await Task.sleep(for: .milliseconds(50))
        }
        throw PseudoTerminal.Failure("The server's newest message in \(channel) is “\(newest ?? "")”, not “\(content)”.")
    }

    /// The server's catalog: every channel, and every channel's members.
    struct Catalog: Decodable {
        struct Channel: Decodable {
            let id: String
            let name: String
            let purpose: String?
            /// Pinned, archived, or none for a recent channel.
            let group: String?
            /// How far you've read it.
            let seenThrough: Int
        }

        struct Member: Decodable {
            let channelId: String
            let name: String
            let role: String?
        }

        let channels: [Channel]
        let members: [Member]

        func channel(named name: String) -> Channel? { channels.first { $0.name == name } }

        func members(of channel: String) -> [Member] {
            members.filter { $0.channelId == self.channel(named: channel)?.id }
        }
    }

    /// Waits until the server's catalog holds what `condition` looks for, as when `toy`'s change arrives.
    func waitForCatalog(_ what: String, until condition: (Catalog) -> Bool) async throws {
        let url = URL(string: "\(address)/api/v1/channels")!
        let deadline = ContinuousClock.now.advanced(by: .seconds(15))
        var catalog: Catalog?
        while ContinuousClock.now < deadline {
            catalog = try JSONDecoder().decode(Catalog.self, from: try await URLSession.shared.data(from: url).0)
            if let catalog, condition(catalog) { return }
            try await Task.sleep(for: .milliseconds(50))
        }
        throw PseudoTerminal.Failure("The server never held \(what): \(catalog.map { "\($0.channels)" } ?? "no catalog").")
    }

    // Waiting for the exit here could hang, since Foundation's waitUntilExit sometimes misses a terminated process's end.
    deinit {
        process.terminate()
    }

    /// The toy-box-apple checkout in the build's scratch path, which holds the tests' bundle.
    private static func checkout() throws -> URL {
        let tests = Bundle(for: DemoServer.self).bundleURL
        var folder = tests.deletingLastPathComponent()
        while folder.path != "/" {
            let checkout = folder.appending(path: "checkouts/toy-box-apple")
            if FileManager.default.fileExists(atPath: checkout.appending(path: "scripts/demo-server/index.ts").path) {
                return checkout
            }
            folder = folder.deletingLastPathComponent()
        }
        throw PseudoTerminal.Failure("There's no toy-box-apple checkout above \(tests.path).")
    }

    private static func freePort() throws -> Int {
        let socket = Darwin.socket(AF_INET, SOCK_STREAM, 0)
        defer { close(socket) }
        var address = sockaddr_in()
        address.sin_family = sa_family_t(AF_INET)
        address.sin_addr.s_addr = inet_addr("127.0.0.1")
        var length = socklen_t(MemoryLayout<sockaddr_in>.size)
        let bound = withUnsafeMutablePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                bind(socket, $0, length) == 0 && getsockname(socket, $0, &length) == 0
            }
        }
        guard bound else { throw PseudoTerminal.Failure("Couldn't find a free port.") }
        return Int(UInt16(bigEndian: address.sin_port))
    }
}
