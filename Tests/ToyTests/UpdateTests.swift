import Starling
import StarlingTesting
import StarlingUpdate
import Testing
@testable import Toy

@Suite(.timeLimit(.minutes(1)))
struct UpdateTests {
    /// The palette checks for an update, and once one's in, Restart to Update leads its actions in its place, beside the
    /// status bar's, for which the keys make way.
    @Test func anUpdateOffersARestartInThePaletteAndTheStatusBar() async throws {
        for (state, offered, missing) in [(.idle, "Check for Updates…", "Restart to Update"),
                                          (.installed("9.9.9"), "Restart to Update", "Check for Updates…")] as [(Updater.State, String, String)] {
            let app = try await Studio.app(update: state)
            let host = TestHost { app.body }
            #expect(host.statusBar.contains("Updated to 9.9.9   ↻ Restart") == (state != .idle))
            host.press(Key("k", .control))
            let rows = host.rows
            let leads = rows[try #require(rows.firstIndex { $0.contains("Actions") }) + 1].contains("Restart to Update")
            #expect(leads == (state != .idle))
            host.type("update")
            #expect(host.screen.contains(offered) && !host.screen.contains(missing))
            guard state != .idle else { continue }
            host.press(.enter)
            #expect(app.updater.state == .restarting && host.statusBar.contains("Restarting…"))
        }
    }
}
