import Foundation
import Observation
import Starling
import StarlingTesting
import Testing
@testable import Toy

@Suite(.timeLimit(.minutes(1)))
struct UpdateTests {
    /// What the install script says, as `toy update` says it, becomes what the status bar shows: up to date, the
    /// version it installed, Homebrew's, or that it couldn't check or couldn't update to the version it was downloading.
    @Test(arguments: [
        (["toy 0.1.1 is up to date."], 0, "", Update.State.upToDate),
        (["Downloading toy 0.1.2…", "Updated toy from 0.1.1 to 0.1.2.", "What's new: https://github.com"], 0, "",
         .installed("0.1.2")),
        (["Downloading toy 0.1.2…"], 1, "toy wasn't updated: toy 0.1.2's download didn't match its checksum.",
         .failed(updating: "0.1.2")),
        ([], 1, "toy wasn't updated: it couldn't find the newest release.", .failed(updating: nil)),
        ([], 1, "toy wasn't updated: Homebrew installed the toy at /opt/homebrew/bin/toy, so it updates it too: brew upgrade toy",
         .homebrews),
    ] as [([String], Int32, String, Update.State)])
    func whatTheScriptSaysIsWhatTheBarShows(lines: [String], status: Int32, errors: String, state: Update.State) {
        #expect(Update.ended(saying: lines, status: status, errors: errors) == state)
    }

    /// Check for Updates… reports in the status bar: up to date for 5 s, and once an update is in, the version and
    /// `↻ Restart`, alone under 100 columns, which a click starts.
    @Test func theStatusBarSaysWhatTheCheckDid() async throws {
        let app = try await Studio.app()
        let host = TestHost(size: Size(columns: 140, rows: 40), reduceMotion: true, wallClock: Studio.now.timeIntervalSince1970) { app.body }
        app.update.set(.checking)
        #expect(host.statusBar.contains("Checking for updates…"))
        app.update.set(.upToDate)
        #expect(host.statusBar.contains("is up to date"))
        host.advance(by: .seconds(5))
        #expect(!host.statusBar.contains("is up to date"))

        app.update.set(.installed("9.9.9"))
        #expect(host.statusBar.contains("Updated to 9.9.9   ↻ Restart"))
        host.resize(to: Size(columns: 58, rows: 40))
        #expect(host.statusBar.contains("↻ Restart"))
        #expect(!host.statusBar.contains("Updated to"))
        let bar = host.statusBar
        let restart = try #require(bar.range(of: "↻ Restart"))
        host.click(at: Point(column: ColumnWidth.of(String(bar[..<restart.lowerBound])) + 2, row: 39))
        #expect(app.update.state == .restarting)
    }

    /// Check for Updates… runs in the background from the palette, and once an update is in, Restart to Update leads
    /// the palette's actions in its place.
    @Test func thePaletteChecksThenOffersTheRestart() async throws {
        let app = try await Studio.app()
        let host = TestHost(size: Size(columns: 140, rows: 40), reduceMotion: true) { app.body }
        host.press(Key("k", .control))
        host.type("check for updates")
        host.press(.enter)
        // A test has no install script, so the check can't run.
        let update = app.update
        for await state in Observations({ update.state }) where state == .failed(updating: nil) { break }
        #expect(host.statusBar.contains("Couldn't check for updates"))

        app.update.set(.installed("9.9.9"))
        host.press(Key("k", .control))
        let actions = try #require(host.screen.split(separator: "\n").firstIndex { $0.contains("Actions") })
        #expect(host.screen.split(separator: "\n")[actions + 1].contains("Restart to Update"))
        #expect(!host.screen.contains("Check for Updates…"))
    }
}
