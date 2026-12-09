import CryptoKit
import Foundation
import Synchronization
import Testing
@testable import Toy

/// GitHub's releases feed and the files it lists, answered in-process, so `toy update` never downloads a real
/// release in a test. It counts what it's asked.
nonisolated final class ReleasesFeed: URLProtocol {
    static let address = URL(string: "https://releases.test/feed")!
    private static let answers = Mutex<[String: Data]>([:])
    private static let asked = Mutex(0)

    static var requests: Int { asked.withLock { $0 } }

    static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [ReleasesFeed.self]
        return URLSession(configuration: configuration)
    }()

    /// Lists `releases` in the feed, newest first, as `(tag, prerelease, draft)`, each with a zip of a `toy` that
    /// prints `printing` or its own version, and the zip's checksum, or `checksum` in its place. A release with no
    /// assets is listed without them.
    static func serve(_ releases: [(tag: String, prerelease: Bool, draft: Bool)], printing: String? = nil,
                      checksum: String? = nil, withoutAssets: Set<String> = []) throws {
        var answers: [String: Data] = [:]
        var feed: [[String: Any]] = []
        for release in releases {
            var assets: [[String: String]] = []
            if !withoutAssets.contains(release.tag) {
                let zip = try zip(printing: printing ?? "toy \(release.tag.dropFirst())")
                let sum = checksum ?? SHA256.hash(data: zip).map { String(format: "%02x", $0) }.joined()
                for (name, data) in [("toy-macos.zip", zip), ("toy-macos.zip.sha256", Data("\(sum)  toy-macos.zip\n".utf8)),
                                     ("toy.dSYM.zip", Data())] {
                    let url = "https://releases.test/\(release.tag)/\(name)"
                    answers[url] = data
                    assets.append(["name": name, "browser_download_url": url])
                }
            }
            feed.append(["tag_name": release.tag, "prerelease": release.prerelease, "draft": release.draft,
                         "html_url": "https://github.com/lostintangent/toy-box-cli/releases/tag/\(release.tag)",
                         "assets": assets])
        }
        answers[address.absoluteString] = try JSONSerialization.data(withJSONObject: feed)
        Self.answers.withLock { $0 = answers }
        asked.withLock { $0 = 0 }
    }

    /// A release's zip: a `toy` at its root that prints `printing` when it's asked its version.
    private static func zip(printing: String) throws -> Data {
        let folder = URL.temporaryDirectory.appending(path: "ReleasesFeed-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let toy = try InstallTests.script(printing: printing, in: folder)
        let zip = folder.appending(path: "toy-macos.zip")
        try InstallTests.run("/usr/bin/ditto", "-c", "-k", "--norsrc", toy.path, zip.path)
        return try Data(contentsOf: zip)
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        Self.asked.withLock { $0 += 1 }
        let data = Self.answers.withLock { $0[request.url!.absoluteString] }
        client!.urlProtocol(self, didReceive: HTTPURLResponse(url: request.url!, statusCode: data == nil ? 404 : 200,
                                                              httpVersion: nil, headerFields: nil)!,
                            cacheStoragePolicy: .notAllowed)
        client!.urlProtocol(self, didLoad: data ?? Data())
        client!.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

/// `toy update` against a fake feed, with a `toy` that's a script printing its version, and the shell completions.
@Suite(.serialized, .timeLimit(.minutes(1)))
struct InstallTests {
    /// A feed with a prerelease, a release, a draft and a release with no binary, newest first.
    static let releases = [(tag: "v0.9.0", prerelease: false, draft: false), ("v0.3.0-beta.1", true, false),
                           ("v0.2.1", false, true), ("v0.2.0", false, false), ("v0.1.0", false, false)]

    /// A release takes the newest release, and a prerelease takes the newest of either.
    @Test(arguments: [("0.1.0", "0.2.0"), ("0.2.0-beta.1", "0.3.0-beta.1"), ("0.2.0", nil)])
    func updatesToTheNewestReleaseItMayTake(running: String, installs: String?) async throws {
        try ReleasesFeed.serve(Self.releases, withoutAssets: ["v0.9.0"])
        let toy = try Self.installed(running)
        defer { try? FileManager.default.removeItem(at: toy.deletingLastPathComponent()) }
        let outcome = try await Self.update(toy, running)
        let version = try #require(Update.Version(running))
        if let installs {
            #expect(outcome == .updated(from: version, to: try #require(Update.Version(installs)),
                                        notes: URL(string: "https://github.com/lostintangent/toy-box-cli/releases/tag/v\(installs)")))
            #expect(outcome.words.hasPrefix("Updated toy from \(running) to \(installs).\nWhat's new: https://github.com"))
        } else {
            #expect(outcome == .upToDate(version))
        }
        #expect(try Self.run(toy.path, "--version") == "toy \(installs ?? running)")
        #expect(try FileManager.default.contentsOfDirectory(atPath: toy.deletingLastPathComponent().path) == ["toy"])
    }

    /// A download that doesn't match its checksum, or doesn't run as the version it claims, leaves toy as it was.
    @Test(arguments: [(String?.none, String?("0000")), (String?("Segmentation fault"), String?.none)])
    func aBadDownloadLeavesToyAsItWas(printing: String?, checksum: String?) async throws {
        try ReleasesFeed.serve(Self.releases, printing: printing, checksum: checksum, withoutAssets: ["v0.9.0"])
        let toy = try Self.installed("0.1.0")
        defer { try? FileManager.default.removeItem(at: toy.deletingLastPathComponent()) }
        await #expect(throws: Update.Failure.self) { try await Self.update(toy, "0.1.0") }
        #expect(try Self.run(toy.path, "--version") == "toy 0.1.0")
        #expect(try FileManager.default.contentsOfDirectory(atPath: toy.deletingLastPathComponent().path) == ["toy"])
    }

    @Test func homebrewsToyIsHomebrewsToUpdate() async throws {
        try ReleasesFeed.serve(Self.releases)
        let outcome = try await Self.update(URL(filePath: "/opt/homebrew/Cellar/toy/0.1.0/bin/toy"), "0.1.0")
        #expect(outcome == .homebrew)
        #expect(outcome.words.hasSuffix("brew upgrade toy"))
        #expect(ReleasesFeed.requests == 0)
    }

    @Test func versionsOrderAsSemanticVersioningOrdersThem() throws {
        let ordered = try ["0.1.0-alpha", "v0.1.0-alpha.1", "0.1.0-alpha.beta", "0.1.0-beta.2", "0.1.0-beta.11", "0.1.0-rc.1",
                       "0.1.0", "0.1.1", "0.10.0", "1.0.0"].map { try #require(Update.Version($0)) }
        #expect(ordered == ordered.sorted())
        #expect(zip(ordered, ordered.dropFirst()).allSatisfy { $0 < $1 })
        #expect(["0.1", "0.1.0.0", "x.1.0", "0.1.0-", "0.1.0-beta..1"].allSatisfy { Update.Version($0) == nil })
    }

    /// Each script reads in its own shell, and bash's completes a command, a shell and a flag.
    @Test func eachShellReadsItsCompletions() throws {
        let folder = URL.temporaryDirectory.appending(path: "InstallTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        for (shell, check) in [("zsh", ["/bin/zsh", "-n"]), ("bash", ["/bin/bash", "-n"]),
                               ("fish", ["/opt/homebrew/bin/fish", "--no-execute"])]
        where FileManager.default.isExecutableFile(atPath: check[0]) {
            let file = folder.appending(path: shell)
            try #require(Completions.script(for: shell)).write(to: file, atomically: true, encoding: .utf8)
            try Self.run(check[0], check[1], file.path)
        }
        func complete(_ words: String) throws -> String {
            try Self.run("/bin/bash", "-c", """
                source \(folder.appending(path: "bash").path)
                COMP_WORDS=(\(words)); COMP_CWORD=$(( ${#COMP_WORDS[@]} - 1 )); _toy; echo "${COMPREPLY[*]}"
                """)
        }
        #expect(try complete("toy upd") == "update")
        #expect(try complete("toy completions ''") == "zsh bash fish")
        #expect(try complete("toy my-mac --re") == "--reduce-motion")
        #expect(try complete("toy update ''") == "")
    }

    /// `toy` at `version`, in a folder of its own, which the test removes.
    private static func installed(_ version: String) throws -> URL {
        let folder = URL.temporaryDirectory.appending(path: "InstallTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return try script(printing: "toy \(version)", in: folder)
    }

    private static func update(_ toy: URL, _ running: String) async throws -> Update.Outcome {
        try await Update(session: ReleasesFeed.session, feed: ReleasesFeed.address, binary: toy,
                         version: try #require(Update.Version(running))).run()
    }

    /// A `toy` in `folder` that prints `printing` and nothing else.
    nonisolated static func script(printing: String, in folder: URL) throws -> URL {
        let toy = folder.appending(path: "toy")
        try "#!/bin/sh\necho '\(printing)'\n".write(to: toy, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: toy.path)
        return toy
    }

    /// Runs a program to its end, expecting it to succeed, and returns what it printed, trimmed.
    @discardableResult
    nonisolated static func run(_ path: String, _ arguments: String...) throws -> String {
        let process = Process()
        process.executableURL = URL(filePath: path)
        process.arguments = arguments
        let output = Pipe()
        process.standardOutput = output
        try process.run()
        let printed = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        #expect(process.terminationStatus == 0, "\(path) \(arguments.joined(separator: " "))")
        return String(decoding: printed, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
