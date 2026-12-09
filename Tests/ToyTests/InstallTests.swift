import Foundation
import Testing
@testable import Toy

/// The shell completions. `toy update` is the install script's, and InstallScript runs it.
struct InstallTests {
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

    /// Runs a program to its end, expecting it to succeed, and returns what it printed, trimmed.
    @discardableResult
    private static func run(_ path: String, _ arguments: String...) throws -> String {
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
