import CryptoKit
import Foundation
import Testing

/// The install script as `curl … | sh` runs it, in a home of the test's own, against a fake releases feed whose toys are
/// scripts that print their version.
@Suite struct InstallScript {
    @Test func installsTheNewestReleaseAndSaysHowToPutItOnThePath() async throws {
        let home = try Home()
        let run = try await home.install(from: [
            Release("v0.1.0"), Release("v0.3.0", draft: true), Release("v0.2.1-beta.1", prerelease: true),
            Release("v0.2.0"), Release("v0.2.2", zip: false),
        ])
        #expect(run.status == 0)
        #expect(try await home.installed() == "toy 0.2.0")
        #expect(run.output.contains(#"echo 'export PATH="$HOME/.local/bin:$PATH"' >> ~/.zshrc"#))
    }

    @Test func takesTheNewestPrereleaseUntilThereIsAReleaseOrTheTagItsPinnedTo() async throws {
        let home = try Home()
        let prereleases = [Release("v0.1.0-alpha.2", prerelease: true), Release("v0.1.0-alpha.10", prerelease: true)]
        #expect(try await home.install(from: prereleases).status == 0)
        #expect(try await home.installed() == "toy 0.1.0-alpha.10")
        #expect(try await home.install(from: prereleases, pinning: "v0.1.0-alpha.2").status == 0)
        #expect(try await home.installed() == "toy 0.1.0-alpha.2")
    }

    @Test(arguments: [Release("v0.2.0", checksumMatches: false), Release("v0.2.0", says: "toy 0.1.9")])
    func leavesTheInstalledToyAsItWasWhenADownloadIsWrong(_ broken: Release) async throws {
        let home = try Home()
        #expect(try await home.install(from: [Release("v0.1.0")]).status == 0)
        let run = try await home.install(from: [broken])
        #expect(run.status == 1)
        #expect(run.output.hasPrefix("Downloading toy 0.2.0…\ntoy wasn't installed: toy 0.2.0's download didn't"))
        let update = try await home.install(from: [broken], updating: "0.1.0")
        #expect(update.output.hasPrefix("Downloading toy 0.2.0…\ntoy wasn't updated: toy 0.2.0's download didn't"))
        #expect(try await home.installed() == "toy 0.1.0")
        #expect(try FileManager.default.contentsOfDirectory(atPath: home.toy.deletingLastPathComponent().path) == ["toy"])
    }

    /// As `toy update` runs it, in the running toy's folder.
    @Test func updatesARunningToyToTheNewestReleaseThenSaysItsUpToDate() async throws {
        let home = try Home()
        let releases = [Release("v0.1.0"), Release("v0.2.0"), Release("v0.3.0-beta.1", prerelease: true)]
        #expect(try await home.install(from: [Release("v0.1.0")]).status == 0)
        let update = try await home.install(from: releases, updating: "0.1.0")
        #expect(update.status == 0)
        #expect(update.output == """
            Downloading toy 0.2.0…
            Updated toy from 0.1.0 to 0.2.0.
            What's new: https://github.com/lostintangent/toy-box-cli/releases/tag/v0.2.0

            """)
        #expect(try await home.installed() == "toy 0.2.0")
        let again = try await home.install(from: releases, updating: "0.2.0")
        #expect(again.status == 0)
        #expect(again.output == "toy 0.2.0 is up to date.\n")
    }

    /// As an alpha's toy update meets the release it led to, and then that release's toy meets the next alpha.
    @Test func updatesARunningPrereleaseToTheNewestPrereleaseThenToItsRelease() async throws {
        let home = try Home()
        var releases = [Release("v0.1.0"), Release("v0.2.0-beta.2", prerelease: true),
                        Release("v0.2.0-beta.10", prerelease: true)]
        #expect(try await home.install(from: releases, pinning: "v0.2.0-beta.2").status == 0)
        #expect(try await home.install(from: releases, updating: "0.2.0-beta.2").status == 0)
        #expect(try await home.installed() == "toy 0.2.0-beta.10")
        releases.append(Release("v0.2.0"))
        #expect(try await home.install(from: releases, updating: "0.2.0-beta.10").status == 0)
        #expect(try await home.installed() == "toy 0.2.0")
        releases.append(Release("v0.3.0-alpha.1", prerelease: true))
        #expect(try await home.install(from: releases, updating: "0.2.0").output == "toy 0.2.0 is up to date.\n")
    }

    /// The built toy updates itself with the copy of this script it holds.
    @Test func toyUpdateRunsTheScriptItHolds() async throws {
        let home = try Home()
        let toy = Bundle(for: Home.self).bundleURL.deletingLastPathComponent().appending(path: "toy")
        #expect(try await home.held(by: toy) == Data(contentsOf: Home.script),
                "toy holds an older install.sh than the tree's, so link it again")
        try FileManager.default.createDirectory(at: home.toy.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: toy, to: home.toy)
        let current = try await home.installed().replacing("toy ", with: "")
        let run = try await home.update(from: [Release("v99.0.0")])
        #expect(run.status == 0)
        #expect(run.output == """
            Downloading toy 99.0.0…
            Updated toy from \(current) to 99.0.0.
            What's new: https://github.com/lostintangent/toy-box-cli/releases/tag/v99.0.0

            """)
        #expect(try await home.installed() == "toy 99.0.0")
    }

    @Test func leavesAToyThatHomebrewInstalledToHomebrew() async throws {
        let home = try Home()
        let cellar = home.folder.appending(path: "Cellar/toy/0.1.0/bin/toy")
        try Release.script(saying: "toy 0.1.0", at: cellar)
        try FileManager.default.createDirectory(at: home.toy.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: home.toy, withDestinationURL: cellar)
        let run = try await home.install(from: [Release("v0.2.0")])
        #expect(run.status == 1)
        #expect(run.output.contains("so it updates it too: brew upgrade toy"))
        #expect(try FileManager.default.destinationOfSymbolicLink(atPath: home.toy.path) == cellar.path)
        // toy update names the folder its binary is in, with links resolved, which is inside the Cellar.
        let update = try await home.install(from: [Release("v0.2.0")], updating: "0.1.0",
                                            into: cellar.deletingLastPathComponent())
        #expect(update.status == 1)
        #expect(try await home.installed() == "toy 0.1.0")
    }
}

/// A release in the fake feed, whose toy prints the version its tag names unless it `says` otherwise.
struct Release: Sendable, CustomTestStringConvertible {
    let tag: String
    var draft = false
    var prerelease = false
    var zip = true
    var says: String?
    var checksumMatches = true

    init(_ tag: String, draft: Bool = false, prerelease: Bool = false, zip: Bool = true, says: String? = nil,
         checksumMatches: Bool = true) {
        (self.tag, self.draft, self.prerelease, self.zip, self.says) = (tag, draft, prerelease, zip, says)
        self.checksumMatches = checksumMatches
    }

    var testDescription: String { checksumMatches ? "a toy that says \(says ?? tag)" : "a checksum that doesn't match" }

    static func script(saying version: String, at url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try "#!/bin/sh\necho '\(version)'\n".write(to: url, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
    }
}

/// A home folder of the test's own, which goes when the test lets it go.
private final class Home {
    let folder = FileManager.default.temporaryDirectory.appending(path: "InstallScript-\(UUID().uuidString)")
    /// Where the script puts toy by default.
    var toy: URL { folder.appending(path: ".local/bin/toy") }

    init() throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    deinit {
        try? FileManager.default.removeItem(at: folder)
    }

    /// What the installed toy says it is.
    func installed() async throws -> String {
        try await run(toy.path, ["--version"]).output.trimmingCharacters(in: .newlines)
    }

    /// The script in the tree.
    static let script = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../scripts/install.sh")
        .standardized

    /// The install script a toy binary holds.
    func held(by toy: URL) async throws -> Data {
        let extracted = folder.appending(path: "held-install.sh")
        _ = try await run("/usr/bin/segedit", [toy.path, "-extract", "__TEXT", "__install_sh", extracted.path])
        return try Data(contentsOf: extracted)
    }

    /// Runs `toy update` from the home's toy, against a feed of these releases.
    func update(from releases: [Release]) async throws -> (status: Int32, output: String) {
        try await run(toy.path, ["update"], environment: try await environment(releases))
    }

    /// Pipes the script to sh against a feed of these releases, with a PATH that doesn't hold where it installs. Given
    /// the version it's `updating`, it updates the toy in `place`, or in the home's, as `toy update` does.
    func install(from releases: [Release], pinning tag: String? = nil, updating current: String? = nil,
                 into place: URL? = nil) async throws -> (status: Int32, output: String) {
        var environment = try await environment(releases)
        environment["TOY_VERSION"] = tag
        environment["TOY_CURRENT"] = current
        if current != nil { environment["TOY_INSTALL_DIR"] = (place ?? toy.deletingLastPathComponent()).path }
        return try await run("/bin/sh", ["-s"], input: Self.script, environment: environment)
    }

    /// A person's terminal in this home, under a UTF-8 locale, with a PATH that doesn't hold where toy goes.
    private func environment(_ releases: [Release]) async throws -> [String: String] {
        ["HOME": folder.path, "PATH": "/usr/bin:/bin:/usr/sbin:/sbin", "SHELL": "/bin/zsh", "LANG": "en_US.UTF-8",
         "TMPDIR": FileManager.default.temporaryDirectory.path,
         "TOY_RELEASES_URL": try await feed(releases).absoluteString]
    }

    /// The releases as GitHub's API lists them, with each download a file beside the feed.
    private func feed(_ releases: [Release]) async throws -> URL {
        let feeds = folder.appending(path: "feeds/\(UUID().uuidString)")
        var entries: [[String: Any]] = []
        for release in releases {
            let downloads = feeds.appending(path: release.tag)
            try Release.script(saying: release.says ?? "toy \(release.tag.dropFirst())", at: downloads.appending(path: "toy"))
            let zip = downloads.appending(path: "toy-macos.zip"), checksum = downloads.appending(path: "toy-macos.zip.sha256")
            _ = try await run("/usr/bin/ditto", ["-c", "-k", "--norsrc", "--noextattr", "--noacl",
                                           downloads.appending(path: "toy").path, zip.path])
            var hash = SHA256.hash(data: try Data(contentsOf: zip)).map { String(format: "%02x", $0) }.joined()
            if !release.checksumMatches { hash = String(hash.reversed()) }
            try "\(hash)  toy-macos.zip\n".write(to: checksum, atomically: true, encoding: .utf8)
            var assets = [["name": "toy-macos.zip.sha256", "browser_download_url": checksum.absoluteString]]
            if release.zip { assets.append(["name": "toy-macos.zip", "browser_download_url": zip.absoluteString]) }
            entries.append(["tag_name": release.tag, "draft": release.draft, "prerelease": release.prerelease,
                            "html_url": "https://github.com/lostintangent/toy-box-cli/releases/tag/\(release.tag)",
                            "assets": assets])
        }
        let feed = feeds.appending(path: "releases.json")
        try JSONSerialization.data(withJSONObject: entries).write(to: feed)
        return feed
    }

    /// Runs a program to its end. Foundation's waitUntilExit can miss a process's end, so this waits on its handler.
    private func run(_ executable: String, _ arguments: [String], input: URL? = nil,
                     environment: [String: String]? = nil) async throws -> (status: Int32, output: String) {
        let process = Process()
        if let input { process.standardInput = try FileHandle(forReadingFrom: input) }
        process.executableURL = URL(filePath: executable)
        process.arguments = arguments
        process.environment = environment
        let output = Pipe()
        process.standardOutput = output
        process.standardError = output
        let status = try await withCheckedThrowingContinuation { (exited: CheckedContinuation<Int32, any Error>) in
            process.terminationHandler = { exited.resume(returning: $0.terminationStatus) }
            do { try process.run() } catch { exited.resume(throwing: error) }
        }
        return (status, String(decoding: output.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self))
    }
}
