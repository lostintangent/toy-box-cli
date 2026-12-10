import CryptoKit
import Foundation
import Network
import Starling
import Synchronization
import Testing

/// The install script as `curl … | sh` runs it, in a home of the test's own, against a stand-in for GitHub whose toys
/// are scripts that print their version.
@Suite struct InstallScript {
    @Test func installsTheNewestReleaseAndSaysHowToPutItOnThePath() async throws {
        let home = try await Home()
        let run = try await home.install(from: [
            Release("v0.1.0"), Release("v0.2.1-beta.1", prerelease: true), Release("v0.2.0"),
        ])
        #expect(run.status == 0)
        #expect(try await home.installed() == "toy 0.2.0")
        #expect(run.output.contains(#"echo 'export PATH="$HOME/.local/bin:$PATH"' >> ~/.zshrc"#))
    }

    @Test func installsTheReleaseOrPrereleaseItsPinnedTo() async throws {
        let home = try await Home()
        let releases = [Release("v0.1.0-alpha.2", prerelease: true), Release("v0.1.0-alpha.10", prerelease: true)]
        #expect(try await home.install(from: releases, pinning: "v0.1.0-alpha.2").status == 0)
        #expect(try await home.installed() == "toy 0.1.0-alpha.2")
        let missing = try await home.install(from: releases, pinning: "0.1.0")
        #expect(missing.status == 1)
        #expect(missing.output.hasSuffix(
            "toy wasn't installed: it couldn't download \(home.github.releases)/download/v0.1.0/toy-macos.zip.\n"))
        // Without a pin it takes only a release, and there isn't one.
        let unpinned = try await home.install(from: releases)
        #expect(unpinned.output ==
                "toy wasn't installed: it couldn't find the newest release at \(home.github.releases)/latest.\n")
        #expect(try await home.installed() == "toy 0.1.0-alpha.2")
    }

    @Test(arguments: [Release("v0.2.0", checksumMatches: false), Release("v0.2.0", says: "toy 0.1.9")])
    func leavesTheInstalledToyAsItWasWhenADownloadIsWrong(_ broken: Release) async throws {
        let home = try await Home()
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
        let home = try await Home()
        let releases = [Release("v0.1.0"), Release("v0.2.0"), Release("v0.3.0-beta.1", prerelease: true)]
        #expect(try await home.install(from: [Release("v0.1.0")]).status == 0)
        let update = try await home.install(from: releases, updating: "0.1.0")
        #expect(update.status == 0)
        #expect(update.output == """
            Downloading toy 0.2.0…
            Updated toy from 0.1.0 to 0.2.0.
            What's new: \(home.github.releases)/tag/v0.2.0

            """)
        #expect(try await home.installed() == "toy 0.2.0")
        let again = try await home.install(from: releases, updating: "0.2.0")
        #expect(again.status == 0)
        #expect(again.output == "toy 0.2.0 is up to date.\n")
    }

    /// As an alpha's toy update meets the release it led to, and a newer alpha after it, which only a pin installs.
    @Test func updatesARunningPrereleaseOnlyToANewerRelease() async throws {
        let home = try await Home()
        var releases = [Release("v0.1.0"), Release("v0.2.0-beta.2", prerelease: true),
                        Release("v0.2.0-beta.10", prerelease: true)]
        #expect(try await home.install(from: releases, pinning: "v0.2.0-beta.2").status == 0)
        let update = try await home.install(from: releases, updating: "0.2.0-beta.2")
        #expect(update.output == "toy 0.2.0-beta.2 is up to date.\n")
        releases.append(Release("v0.2.0"))
        #expect(try await home.install(from: releases, updating: "0.2.0-beta.2").status == 0)
        #expect(try await home.installed() == "toy 0.2.0")
    }

    /// The built toy updates itself with the copy of this script it holds.
    @Test func toyUpdateRunsTheScriptItHolds() async throws {
        let home = try await Home()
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
            What's new: \(home.github.releases)/tag/v99.0.0

            """)
        #expect(try await home.installed() == "toy 99.0.0")
    }

    /// Check for Updates… in a running toy installs the newer version over it, and Restart starts that version in the
    /// same process, on the channel that was open with its draft, without leaving the alternate screen.
    @Test func checkForUpdatesRestartsIntoTheNewVersionOnTheSameChannel() async throws {
        let home = try await Home(), server = try await DemoServer()
        // The new version is this build under another number, from a folder of its own.
        let built = try Toy.binary(), newer = home.folder.appending(path: "newer/toy")
        for copy in [home.toy, newer] {
            try FileManager.default.createDirectory(at: copy.deletingLastPathComponent(), withIntermediateDirectories: true)
            try FileManager.default.copyItem(at: built, to: copy)
        }
        // toy inherits the test's environment, which a release's job pins to its own tag for build.sh.
        var environment = try await home.environment([Release("v99.0.0", starting: newer)])
        environment["TOY_VERSION"] = ""
        let toy = try Toy([server.address], binary: home.toy, environment: environment)
        try await toy.terminal.wait(for: "the request, with the composer's keys") { screen in
            screen.screen.contains("Needs your reply") && screen.statusBar.contains("⌃G editor")
        }
        try await toy.terminal.press(.left)
        try await toy.terminal.wait(for: "the list's keys") { $0.statusBar.contains("↑↓ move") }
        try await toy.terminal.press(.up, .enter)
        try await toy.terminal.wait(for: "Release checklist's composer") {
            $0.statusBar.contains("Release checklist") && $0.statusBar.contains("⌃G editor")
        }
        try await toy.terminal.type("Kept across the restart")
        try await toy.perform("Check for Updates…")
        try await toy.terminal.wait(for: "the update in, with Restart") {
            $0.statusBar.contains("Updated to 99.0.0") && $0.statusBar.contains("↻ Restart")
        }
        try await toy.perform("Restart to Update")
        final class Screens: @unchecked Sendable { var entered = 0 }
        let screens = Screens(), process = toy.terminal.processIdentifier
        try await toy.terminal.wait(for: "the new version on Release checklist, with the draft") { screen in
            screens.entered = screen.alternateScreenEntries
            return Self.process(process, runs: newer) && screen.statusBar.contains("Release checklist")
                && screen.draft == "Kept across the restart" && !screen.screen.contains("Restart")
        }
        #expect(screens.entered == 1)
        #expect(try await toy.terminal.quit() == 0)
    }

    /// Whether a process runs `binary`, which it names with links resolved, as in /private/var.
    private static func process(_ process: pid_t, runs binary: URL) -> Bool {
        var running = [CChar](repeating: 0, count: Int(MAXPATHLEN)), resolved = running
        guard proc_pidpath(process, &running, UInt32(running.count)) > 0, realpath(binary.path, &resolved) != nil else {
            return false
        }
        return strcmp(running, resolved) == 0
    }

    @Test func leavesAToyThatHomebrewInstalledToHomebrew() async throws {
        let home = try await Home()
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

/// A release on the stand-in for GitHub, whose toy prints the version its tag names unless it `says` otherwise, and
/// asked for anything but its version, starts the binary it's `starting`, if any.
struct Release: Sendable, CustomTestStringConvertible {
    let tag: String
    var prerelease = false
    var says: String?
    var checksumMatches = true
    var starting: URL?

    init(_ tag: String, prerelease: Bool = false, says: String? = nil, checksumMatches: Bool = true,
         starting: URL? = nil) {
        (self.tag, self.prerelease, self.says, self.checksumMatches) = (tag, prerelease, says, checksumMatches)
        self.starting = starting
    }

    var testDescription: String { checksumMatches ? "a toy that says \(says ?? tag)" : "a checksum that doesn't match" }

    static func script(saying version: String, starting binary: URL? = nil, at url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let otherwise = binary.map { "exec '\($0.path)' \"$@\"" } ?? "echo '\(version)'"
        try "#!/bin/sh\nif [ \"$1\" = --version ]; then echo '\(version)'; else \(otherwise); fi\n"
            .write(to: url, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
    }
}

/// GitHub's release links as the install script meets them, on a port of the test's own: releases/latest redirects to
/// the newest release's page, as GitHub's does to the one made last that isn't a prerelease, and each release serves
/// its downloads. It's the proxy for every other address too, which it answers as GitHub's API answers an office that
/// has used its share: 403.
private final class GitHub: Sendable {
    var address: String { "http://127.0.0.1:\(listener.port?.rawValue ?? 0)" }
    /// Where the releases' pages are, as TOY_RELEASES names them.
    var releases: URL { URL(string: "\(address)/releases")! }
    private let listener: NWListener
    private typealias Page = (status: Int, location: String?, body: Data)
    private let pages = Mutex<[String: Page]>([:])

    init() async throws {
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: .any)
        listener = try NWListener(using: parameters)
        listener.newConnectionHandler = { [weak self] connection in
            connection.start(queue: .global())
            self?.answer(connection)
        }
        try await withCheckedThrowingContinuation { (ready: CheckedContinuation<Void, any Error>) in
            listener.stateUpdateHandler = { [listener] state in
                switch state {
                case .ready: ready.resume()
                case .failed(let error): ready.resume(throwing: error)
                default: return
                }
                listener.stateUpdateHandler = nil
            }
            listener.start(queue: .global())
        }
    }

    deinit {
        listener.cancel()
    }

    /// Serves these releases, made in this order, with each one's zip from its `downloads` folder.
    func serve(_ made: [(release: Release, downloads: URL)]) throws {
        let path = releases.path()
        var pages: [String: Page] = [:]
        if let latest = made.last(where: { !$0.release.prerelease })?.release.tag {
            pages["\(path)/latest"] = (302, "\(releases)/tag/\(latest)", Data())
        }
        for (release, downloads) in made {
            for name in ["toy-macos.zip", "toy-macos.zip.sha256"] {
                pages["\(path)/download/\(release.tag)/\(name)"] =
                    (200, nil, try Data(contentsOf: downloads.appending(path: name)))
            }
        }
        self.pages.withLock { $0 = pages }
    }

    /// Reads a request's first line, then answers with its page, 404 for a release's page it hasn't got, or 403 for
    /// any other address, and hangs up.
    private func answer(_ connection: NWConnection, after received: Data = Data()) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { [self] data, _, complete, error in
            let request = received + (data ?? Data())
            guard let line = request.firstRange(of: Data("\r\n".utf8)) else {
                if complete || error != nil { connection.cancel() } else { answer(connection, after: request) }
                return
            }
            let target = String(decoding: request[..<line.lowerBound], as: UTF8.self).split(separator: " ").dropFirst()
                .first.map(String.init) ?? ""
            let page = pages.withLock { $0[target] } ?? (target.hasPrefix(releases.path()) ? 404 : 403, nil, Data())
            var head = "HTTP/1.1 \(page.status) Answer\r\nContent-Length: \(page.body.count)\r\n"
            if let location = page.location { head += "Location: \(location)\r\n" }
            connection.send(content: Data("\(head)Connection: close\r\n\r\n".utf8) + page.body,
                            completion: .contentProcessed { _ in connection.cancel() })
        }
    }
}

/// A home folder of the test's own, which goes when the test lets it go.
private final class Home {
    let folder = FileManager.default.temporaryDirectory.appending(path: "InstallScript-\(UUID().uuidString)")
    let github: GitHub
    /// Where the script puts toy by default.
    var toy: URL { folder.appending(path: ".local/bin/toy") }

    init() async throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        github = try await GitHub()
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

    /// Runs `toy update` from the home's toy, against these releases.
    func update(from releases: [Release]) async throws -> (status: Int32, output: String) {
        try await run(toy.path, ["update"], environment: try await environment(releases))
    }

    /// Pipes the script to sh against these releases, with a PATH that doesn't hold where it installs. Given the
    /// version it's `updating`, it updates the toy in `place`, or in the home's, as `toy update` does.
    func install(from releases: [Release], pinning tag: String? = nil, updating current: String? = nil,
                 into place: URL? = nil) async throws -> (status: Int32, output: String) {
        var environment = try await environment(releases)
        environment["TOY_VERSION"] = tag
        environment["TOY_CURRENT"] = current
        if current != nil { environment["TOY_INSTALL_DIR"] = (place ?? toy.deletingLastPathComponent()).path }
        return try await run("/bin/sh", ["-s"], input: Self.script, environment: environment)
    }

    /// A person's terminal in this home, under a UTF-8 locale, with a PATH that doesn't hold where toy goes, and GitHub
    /// serving these releases as the only server it reaches.
    func environment(_ releases: [Release]) async throws -> [String: String] {
        let made = folder.appending(path: "releases/\(UUID().uuidString)")
        var downloads: [(release: Release, downloads: URL)] = []
        for release in releases {
            let folder = made.appending(path: release.tag)
            try Release.script(saying: release.says ?? "toy \(release.tag.dropFirst())", starting: release.starting,
                               at: folder.appending(path: "toy"))
            let zip = folder.appending(path: "toy-macos.zip")
            _ = try await run("/usr/bin/ditto", ["-c", "-k", "--norsrc", "--noextattr", "--noacl",
                                           folder.appending(path: "toy").path, zip.path])
            var hash = SHA256.hash(data: try Data(contentsOf: zip)).map { String(format: "%02x", $0) }.joined()
            if !release.checksumMatches { hash = String(hash.reversed()) }
            try "\(hash)  toy-macos.zip\n".write(to: folder.appending(path: "toy-macos.zip.sha256"), atomically: true,
                                                  encoding: .utf8)
            downloads.append((release, folder))
        }
        try github.serve(downloads)
        return ["HOME": folder.path, "PATH": "/usr/bin:/bin:/usr/sbin:/sbin", "SHELL": "/bin/zsh",
                "LANG": "en_US.UTF-8", "TMPDIR": FileManager.default.temporaryDirectory.path,
                "TOY_RELEASES": github.releases.absoluteString,
                "http_proxy": github.address, "https_proxy": github.address, "no_proxy": "127.0.0.1"]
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
