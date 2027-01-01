import CryptoKit
import Foundation
import Starling
import StarlingTesting
import Testing

/// Starling proves the installer and an update. This proves what toy brings to one.
@Suite struct InstallTests {
    /// Check for Updates… in a running toy installs the newer version over it, and Restart starts that version in the
    /// same process, on the channel that was open with its draft, without leaving the alternate screen.
    @Test func checkForUpdatesRestartsIntoTheNewVersionOnTheSameChannel() async throws {
        let home = FileManager.default.temporaryDirectory.appending(path: "InstallTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: home) }
        let (installed, github) = (home.appending(path: "bin/toy"), home.appending(path: "github"))
        try FileManager.default.createDirectory(at: installed.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: Toy.binary(), to: installed)
        let version = try await Self.release(of: Toy.binary(), at: github)

        let server = try await DemoServer()
        let toy = try Toy([server.address], binary: installed, environment: ["PATH": "\(github.path):/usr/bin:/bin:/usr/sbin:/sbin"])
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
        try await toy.terminal.wait(for: "the update in, with Restart") { $0.statusBar.contains("Updated to \(version)   ↻ Restart") }
        try await toy.perform("Restart to Update")
        try await toy.terminal.wait(for: "the new version on Release checklist, with the draft") { screen in
            screen.statusBar.contains("Release checklist") && screen.draft == "Kept across the restart"
                && !screen.screen.contains("Restart") && screen.alternateScreenEntries == 1
        }
        #expect(try await toy.terminal.quit() == 0)
    }

    /// install.sh, which Mutation runs from main the first time someone types toy, runs Starling's installer at the
    /// revision toy is built with, for toy's repository, with the tag and folder asked for, and fails when it can't get
    /// the installer.
    @Test func installRunsStarlingsInstallerAtTheRevisionToyPins() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "InstallTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let resolved = try JSONDecoder().decode(Resolved.self,
                                                from: Data(contentsOf: Self.root.appending(path: "Package.resolved")))
        let pinned = try #require(resolved.pins.first { $0.identity == "starling" }?.state.revision)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        func curl(_ lines: String) throws {
            let curl = folder.appending(path: "curl")
            try "#!/bin/sh\n\(lines)\n".write(to: curl, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: curl.path)
        }
        // A curl that answers only for the pinned installer, with one that says what it was asked.
        try curl("""
            case "$*" in
              *raw.githubusercontent.com/lostintangent/starling/\(pinned)/Sources/StarlingUpdate/install.sh*)
                echo 'for argument; do echo "$argument"; done' ;;
              *) exit 22 ;;
            esac
            """)
        func install(_ environment: [String: String]) async throws -> (status: Int32, output: String) {
            try await Self.run("/bin/sh", [Self.root.appending(path: "scripts/install.sh").path],
                               environment: environment.merging(["PATH": "\(folder.path):/usr/bin:/bin"]) { $1 })
        }
        let newest = try await install([:])
        #expect(newest.status == 0
            && newest.output == "lostintangent/toy-box-cli\n--name\ntoy\n--identifier\ndev.toybox.toy\n")
        let asked = try await install(["TOY_VERSION": "v0.2.0", "TOY_INSTALL_DIR": "/tmp/a folder"])
        #expect(asked.status == 0
            && asked.output == "lostintangent/toy-box-cli\n--name\ntoy\n--identifier\ndev.toybox.toy\n--version\nv0.2.0\n"
                + "--to\n/tmp/a folder\n")
        try curl("exit 22")
        let failed = try await install([:])
        #expect(failed.status == 1
            && failed.output == "toy wasn't installed: it couldn't download Starling's installer.\n")
    }

    /// The repository's folder.
    private static let root = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../..").standardized

    private struct Resolved: Decodable {
        struct Pin: Decodable {
            struct State: Decodable { let revision: String }
            let identity: String
            let state: State
        }
        let pins: [Pin]
    }

    /// Runs a program to its end. Foundation's waitUntilExit can miss a process's end, so this waits on its handler.
    private static func run(_ executable: String, _ arguments: [String],
                            environment: [String: String]? = nil) async throws -> (status: Int32, output: String) {
        let process = Process(), output = Pipe()
        process.executableURL = URL(filePath: executable)
        process.arguments = arguments
        process.environment = environment
        process.standardOutput = output
        process.standardError = output
        let status = try await withCheckedThrowingContinuation { (exited: CheckedContinuation<Int32, any Error>) in
            process.terminationHandler = { exited.resume(returning: $0.terminationStatus) }
            do { try process.run() } catch { exited.resume(throwing: error) }
        }
        return (status, String(decoding: output.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self))
    }

    /// A folder that stands in for GitHub, holding one release, and the curl that downloads it. The release's toy is
    /// `binary` signed as toy's releases are, under a newer version of as many characters, written into the Info.plist it
    /// holds, so it runs as the new version. It returns that version.
    private static func release(of binary: URL, at github: URL) async throws -> String {
        let plist = try Data(contentsOf: root.appending(path: "Sources/Main/Info.plist"))
        let info = try #require(PropertyListSerialization.propertyList(from: plist, format: nil) as? [String: Any])
        let current = try #require(info["CFBundleShortVersionString"] as? String)
        let version = String(current.map { $0.isNumber ? "9" : $0 })
        var toy = try Data(contentsOf: binary)
        toy.replaceSubrange(try #require(toy.firstRange(of: plist)), with: Data(String(decoding: plist, as: UTF8.self)
            .replacing("<string>\(current)</string>", with: "<string>\(version)</string>").utf8))
        let app = github.appending(path: "release/toy"), zip = github.appending(path: "toy-macos.zip")
        try FileManager.default.createDirectory(at: app.deletingLastPathComponent(), withIntermediateDirectories: true)
        try toy.write(to: app)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: app.path)
        _ = try await run("/usr/bin/codesign", ["--force", "--sign", "-", "--identifier", "dev.toybox.toy", app.path])
        _ = try await run("/usr/bin/ditto", ["-c", "-k", "--norsrc", app.path, zip.path])
        let hash = SHA256.hash(data: try Data(contentsOf: zip)).map { String(format: "%02x", $0) }.joined()
        try hash.write(to: github.appending(path: "toy-macos.zip.sha256"), atomically: true, encoding: .utf8)
        let curl = github.appending(path: "curl")
        try """
            #!/bin/sh
            case "$*" in
              */releases/latest) printf 'https://github.com/lostintangent/toy-box-cli/releases/tag/v\(version)' ;;
              *) cp "$(dirname "$0")/${2##*/}" "$4" ;;
            esac
            """.write(to: curl, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: curl.path)
        return version
    }
}
