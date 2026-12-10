import Starling
import Testing

/// The shell around the panes, wherever `toy` runs.
@Suite struct ShellTests {
    /// Inside tmux, toy sits above tmux's status line. Narrowed to 58 columns, as in a split beside an editor or over
    /// SSH from a phone, the list folds away for the request, and comes back as a drawer that Esc closes and that opens
    /// another channel. ⌃B is tmux's prefix, so a person presses it twice to send it through.
    @Test func narrowsToFiftyEightColumnsInsideTmuxWithTheListAsADrawer() async throws {
        let server = try await DemoServer()
        let toy = try Toy([server.address], size: Size(columns: 140, rows: 30), insideTmux: true)
        try await toy.terminal.wait(for: "the list docked beside the request, above tmux's status line") { screen in
            screen.screen.contains("Toy Box") && screen.screen.contains("Needs your reply")
                && screen.text(ofRow: 29).hasPrefix("[0]")
        }

        // The composer has the keyboard, so the list folds away and the request takes the width.
        try await toy.terminal.resize(to: Size(columns: 58, rows: 30))
        try await toy.terminal.wait(for: "the request across the width, with no list") { screen in
            !screen.screen.contains("Toy Box") && screen.screen.contains("Where should the shared library sit")
                && screen.text(ofRow: 28).contains("↑ messages")
        }

        try await toy.terminal.press(Key("b", .control), Key("b", .control))
        try await toy.terminal.wait(for: "the list as a drawer, which Esc closes") {
            $0.screen.contains("Toy Box") && $0.text(ofRow: 28).contains("⎋ close")
        }
        try await toy.terminal.press(.escape)
        try await toy.terminal.wait(for: "the drawer closed") { !$0.screen.contains("Toy Box") }
        try await toy.terminal.press(Key("b", .control), Key("b", .control))
        try await toy.terminal.wait(for: "the list as a drawer") { $0.screen.contains("Toy Box") }
        try await toy.terminal.press(.up, .enter)
        try await toy.terminal.wait(for: "Release checklist open") { $0.text(ofRow: 28).contains("Release checklist") }
        #expect(try await toy.terminal.quit() == 0)
    }
}
