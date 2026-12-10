import Starling
import Testing

/// The channel list as a person meets it on opening `toy`.
@Suite struct ChannelListTests {
    /// toy lands on the channel that needs you, with the total in the status bar. Another channel opens from the list,
    /// and going back draws the first exactly as it landed, with no row laid out from the other channel.
    @Test func opensOnTheChannelThatNeedsYouThenSwitchesToAnotherAndBack() async throws {
        let server = try await DemoServer()
        let toy = try Toy([server.address])
        // The request's pictures draw in place of their names once they've loaded, and then the transcript holds still.
        let landing = Toy.transcript(of: try await toy.terminal.wait(for: "Studio demo, with its total and pictures") {
            $0.statusBar.contains("Studio demo") && $0.statusBar.contains("? 1 needs you")
                && Toy.transcript(of: $0).contains { $0.contains("▀▀▀") } && !$0.screen.contains(".png")
        })
        // From the composer, Esc browses the messages and ← gives the docked list the keyboard.
        try await toy.terminal.press(.escape, .left)
        try await toy.terminal.wait(for: "the list's keys") { $0.statusBar.contains("↑↓ move") }
        try await toy.terminal.press(.up, .enter)
        try await toy.terminal.wait(for: "Release checklist open, with its transcript") {
            $0.statusBar.contains("Release checklist") && $0.screen.contains("Is the checklist ready for the next release?")
        }
        try await toy.terminal.press(Key("n", .alt))
        try await toy.terminal.wait(for: "Studio demo's transcript as it landed") { Toy.transcript(of: $0) == landing }
        #expect(try await toy.terminal.quit() == 0)
    }
}
