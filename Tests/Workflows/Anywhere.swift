import Starling
import Testing

/// `toy` narrowed to 58 columns, as in a split beside an editor or over SSH from a phone: the transcript fills the
/// width, and the channel list comes and goes as a drawer.
@Suite struct Anywhere {
    @Test func narrowsToTheTranscriptAndBringsTheListBackAsADrawer() async throws {
        let server = try await DemoServer()
        let toy = try Toy([server.address])
        try await toy.terminal.wait(for: "the list docked beside the request") {
            $0.screen.contains("Toy Box") && $0.screen.contains("Needs your reply")
        }

        // The composer has the keyboard, so the list folds away and the request takes the width.
        try await toy.terminal.resize(to: Size(columns: 58, rows: 30))
        try await toy.terminal.wait(for: "the request across the width, with no list") { screen in
            !screen.screen.contains("Toy Box") && screen.screen.contains("Needs your reply")
                && screen.screen.contains("Where should the shared library sit")
        }

        // ⌃B slides the list in as a drawer, and the status bar keeps Esc to close it.
        try await toy.terminal.press(Key("b", .control))
        try await toy.terminal.wait(for: "the list as a drawer at 58 columns") {
            $0.screen.contains("Toy Box") && $0.text(ofRow: 29).contains("⎋ close")
        }
        try await toy.terminal.press(.escape)
        try await toy.terminal.wait(for: "the drawer closed") { !$0.screen.contains("Toy Box") }
        try await toy.terminal.press(Key("b", .control))
        try await toy.terminal.wait(for: "the list as a drawer") { $0.screen.contains("Toy Box") }
        try await toy.terminal.press(.up, .enter)
        try await toy.terminal.wait(for: "Release checklist open") {
            $0.text(ofRow: $0.size.rows - 1).contains("Release checklist")
        }
        #expect(try await toy.terminal.quit() == 0)
    }

    /// Inside tmux, toy sits above tmux's status line, answers the request in one key, and brings the list out as a
    /// drawer. ⌃B is tmux's prefix, so a person presses it twice to send it through.
    @Test func answersAndBringsTheListOutInsideTmux() async throws {
        let server = try await DemoServer()
        let toy = try Toy([server.address], size: Size(columns: 58, rows: 30), insideTmux: true)
        try await toy.terminal.wait(for: "the request above tmux's status line") { screen in
            screen.screen.contains("Needs your reply") && screen.text(ofRow: 28).contains("⇧⏎ new line")
                && screen.text(ofRow: 29).hasPrefix("[0]")
        }
        try await toy.terminal.press(Key("1"))
        try await toy.terminal.wait(for: "the request, replied") { $0.screen.contains("Replied") }
        try await server.waitForMessage("Near the entrance, so visitors can find it", in: "studio-demo")

        try await toy.terminal.press(Key("b", .control), Key("b", .control))
        try await toy.terminal.wait(for: "the list as a drawer") {
            $0.screen.contains("Toy Box") && $0.text(ofRow: 28).contains("↑↓ move")
        }
        try await toy.terminal.press(.up, .enter)
        // tmux's status line takes the last row, so toy's is the one above it.
        try await toy.terminal.wait(for: "Release checklist open") { $0.text(ofRow: 28).contains("Release checklist") }
        #expect(try await toy.terminal.quit() == 0)
    }
}
