import CryptoKit
import Foundation

/// `toy update`: the newest release of `toy` on GitHub, put in place of the binary that's running. It reads the feed
/// the install script reads and takes a prerelease only when the running build is one. The download must match its
/// checksum and then run as the version it claims before it's renamed over the running binary, so a failure anywhere
/// leaves `toy` as it was. A `toy` in Homebrew's Cellar is Homebrew's to update.
struct Update {
    static let feed = URL(string: "https://api.github.com/repos/lostintangent/toy-box-cli/releases?per_page=100")!
    /// Each release's zip, with `toy` at its root, and its checksum beside it as `shasum -a 256` writes it.
    static let asset = "toy-macos.zip"
    static let checksum = "toy-macos.zip.sha256"

    let session: URLSession
    let feed: URL
    /// The running binary, with its links resolved.
    let binary: URL
    let version: Version

    enum Outcome: Equatable {
        case homebrew
        case upToDate(Version)
        case updated(from: Version, to: Version, notes: URL?)

        var words: String {
            switch self {
            case .homebrew: "Homebrew installed this toy, so it updates it too: brew upgrade toy"
            case .upToDate(let version): "toy \(version) is up to date."
            case .updated(let from, let to, let notes):
                "Updated toy from \(from) to \(to)." + (notes.map { "\nWhat's new: \($0.absoluteString)" } ?? "")
            }
        }
    }

    func run() async throws -> Outcome {
        if binary.pathComponents.contains("Cellar") { return .homebrew }
        let candidates = try await releases().filter {
            !$0.isDraft && (!$0.isPrerelease || version.isPrerelease) && $0.asset(Self.asset) != nil
                && $0.asset(Self.checksum) != nil
        }
        let versioned = candidates.compactMap { release in release.version.map { (release, $0) } }
            .filter { version.isPrerelease || !$0.1.isPrerelease }
        guard let (release, newest) = versioned.max(by: { $0.1 < $1.1 }), newest > version else { return .upToDate(version) }
        try await install(release, newest)
        return .updated(from: version, to: newest, notes: release.page)
    }

    private func releases() async throws -> [Release] {
        var request = URLRequest(url: feed)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("toy/\(version)", forHTTPHeaderField: "User-Agent")
        let data: Data
        do {
            data = try await fetch(request)
        } catch {
            throw Failure.feed(error.localizedDescription)
        }
        do {
            return try JSONDecoder().decode([Release].self, from: data)
        } catch {
            throw Failure.feed("its answer wasn't a list of releases")
        }
    }

    /// Downloads, checks and runs the release in a folder beside the binary, so the rename that puts it in place is
    /// atomic, then renames it over the binary. The folder goes however it ends.
    private func install(_ release: Release, _ newest: Version) async throws {
        let folder = binary.deletingLastPathComponent()
        let staging = folder.appending(path: ".toy-update-\(UUID().uuidString)", directoryHint: .isDirectory)
        do {
            try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: false)
        } catch {
            throw Failure.cannotWrite(folder)
        }
        defer { try? FileManager.default.removeItem(at: staging) }

        let archive: Data, checksum: Data
        do {
            archive = try await fetch(URLRequest(url: release.asset(Self.asset)!))
            checksum = try await fetch(URLRequest(url: release.asset(Self.checksum)!))
        } catch {
            throw Failure.download(newest, error.localizedDescription)
        }
        let expected = String(decoding: checksum, as: UTF8.self).split(whereSeparator: \.isWhitespace).first
        let digest = SHA256.hash(data: archive).map { String(format: "%02x", $0) }.joined()
        guard expected?.lowercased() == digest else { throw Failure.checksum(newest) }

        let zip = staging.appending(path: Self.asset)
        let new = staging.appending(path: "toy")
        try archive.write(to: zip)
        guard try await Self.run("/usr/bin/ditto", ["-x", "-k", zip.path, staging.path]).status == 0,
              (try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: new.path)) != nil
        else { throw Failure.broken(newest) }
        let (status, output) = try await Self.run(new.path, ["--version"])
        let ran = output.trimmingCharacters(in: .whitespacesAndNewlines)
        guard status == 0, ran.hasPrefix("toy "), Version(String(ran.dropFirst(4))) == newest else {
            throw Failure.broken(newest)
        }
        guard rename(new.path, binary.path) == 0 else { throw Failure.cannotWrite(folder) }
    }

    private func fetch(_ request: URLRequest) async throws -> Data {
        let (data, response) = try await session.data(for: request)
        if let response = response as? HTTPURLResponse, !(200..<300).contains(response.statusCode) {
            throw Failure.status(response.statusCode)
        }
        return data
    }

    /// Runs a program to its end, and returns its status and what it printed. It waits on the process's termination
    /// handler, since `waitUntilExit` can park in the run loop for good after the process has exited, and it reads
    /// the output off the cooperative pool.
    nonisolated private static func run(_ path: String, _ arguments: [String]) async throws -> (status: Int32, output: String) {
        let process = Process()
        process.executableURL = URL(filePath: path)
        process.arguments = arguments
        let output = Pipe()
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        let status = try await withCheckedThrowingContinuation { (exited: CheckedContinuation<Int32, any Error>) in
            process.terminationHandler = { exited.resume(returning: $0.terminationStatus) }
            do { try process.run() } catch { exited.resume(throwing: error) }
        }
        let printed = await withCheckedContinuation { (read: CheckedContinuation<Data, Never>) in
            DispatchQueue.global().async { read.resume(returning: output.fileHandleForReading.readDataToEndOfFile()) }
        }
        return (status, String(decoding: printed, as: UTF8.self))
    }

    /// A release as GitHub's feed lists it.
    struct Release: Decodable {
        let tag: String
        let isDraft: Bool
        let isPrerelease: Bool
        let page: URL?
        let assets: [Asset]

        struct Asset: Decodable {
            let name: String
            let url: URL

            enum CodingKeys: String, CodingKey {
                case name
                case url = "browser_download_url"
            }
        }

        enum CodingKeys: String, CodingKey {
            case tag = "tag_name", isDraft = "draft", isPrerelease = "prerelease", page = "html_url", assets
        }

        var version: Version? { Version(tag) }

        func asset(_ name: String) -> URL? { assets.first { $0.name == name }?.url }
    }

    /// A semantic version, as a tag such as `v0.2.0-beta.1` or the Info.plist's `0.2.0` writes it, ordered as
    /// semantic versioning orders them, so a prerelease comes before its release.
    nonisolated struct Version: Comparable, CustomStringConvertible, Sendable {
        let numbers: [Int]
        /// The prerelease's dot-separated identifiers, or none for a release.
        let prerelease: [Substring]

        init?(_ text: String) {
            let text = text.hasPrefix("v") ? text.dropFirst() : Substring(text)
            let withoutBuild = text.split(separator: "+", maxSplits: 1, omittingEmptySubsequences: false)[0]
            let parts = withoutBuild.split(separator: "-", maxSplits: 1, omittingEmptySubsequences: false)
            let numbers = parts[0].split(separator: ".", omittingEmptySubsequences: false).map { Int($0) }
            guard numbers.count == 3, numbers.allSatisfy({ ($0 ?? -1) >= 0 }) else { return nil }
            self.numbers = numbers.map { $0! }
            prerelease = parts.count > 1 ? parts[1].split(separator: ".", omittingEmptySubsequences: false) : []
            guard !prerelease.contains(where: \.isEmpty) else { return nil }
        }

        var isPrerelease: Bool { !prerelease.isEmpty }

        var description: String {
            numbers.map(String.init).joined(separator: ".") + (isPrerelease ? "-" + prerelease.joined(separator: ".") : "")
        }

        static func < (lhs: Version, rhs: Version) -> Bool {
            if lhs.numbers != rhs.numbers { return lhs.numbers.lexicographicallyPrecedes(rhs.numbers) }
            if lhs.isPrerelease != rhs.isPrerelease { return lhs.isPrerelease }
            for (left, right) in zip(lhs.prerelease, rhs.prerelease) where left != right {
                switch (Int(left), Int(right)) {
                case let (left?, right?): return left < right
                case (.some, nil): return true
                case (nil, .some): return false
                case (nil, nil): return left < right
                }
            }
            return lhs.prerelease.count < rhs.prerelease.count
        }
    }

    nonisolated enum Failure: LocalizedError {
        case unversioned
        case feed(String)
        case status(Int)
        case download(Version, String)
        case checksum(Version)
        case broken(Version)
        case cannotWrite(URL)

        var errorDescription: String? {
            switch self {
            case .unversioned: "This toy was built without a version, so it can't tell which release is newer."
            case .feed(let reason): "toy couldn't check for a newer release: \(reason)."
            case .status(let status): "GitHub answered \(status)"
            case .download(let version, let reason): "toy couldn't download toy \(version): \(reason)."
            case .checksum(let version): "toy \(version)'s download didn't match its checksum, so toy is unchanged."
            case .broken(let version): "toy \(version)'s download didn't run, so toy is unchanged."
            case .cannotWrite(let folder):
                "toy can't write to \(folder.path), so it's unchanged. Run sudo toy update, or install toy where you can write."
            }
        }
    }
}

extension ToyApp {
    /// `toy update`, which prints what it did and returns the process's exit status.
    public static func update() async -> Int32 {
        do {
            guard let version = Update.Version(ToyApp.version) else { throw Update.Failure.unversioned }
            let binary = (Bundle.main.executableURL ?? URL(filePath: CommandLine.arguments[0])).resolvingSymlinksInPath()
            print(try await Update(session: .shared, feed: Update.feed, binary: binary, version: version).run().words)
            return 0
        } catch {
            FileHandle.standardError.write(Data((error.localizedDescription + "\n").utf8))
            return 1
        }
    }
}
