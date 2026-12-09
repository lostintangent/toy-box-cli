import Starling
import Testing

/// Open `toy` and land on the channel that needs you most, with what needs you in the list and the total in the status
/// bar, then move through the list and back to what needs you.
@Suite struct SeeWhatNeedsYou {
    @Test func opensOnTheChannelWaitingForYouWithWhatNeedsYouInTheStatusBar() async throws {
        let server = try await DemoServer()
        let toy = try Toy([server.address])
        try await toy.terminal.wait(for: "Studio demo open, with the total") {
            $0.statusBar.contains("Studio demo") && $0.statusBar.contains("? 1 needs you")
        }
        #expect(try await toy.terminal.quit() == 0)
    }

    @Test func opensAnotherChannelFromTheListThenGoesBackToWhatNeedsYou() async throws {
        let server = try await DemoServer()
        let toy = try Toy([server.address])
        try await toy.terminal.wait(for: "Studio demo open") { $0.statusBar.contains("Studio demo") }
        let landing = try await toy.settledTranscript()
        // From the composer, Esc browses the messages and ← gives the docked list the keyboard.
        try await toy.terminal.press(.escape, .left)
        try await toy.terminal.wait(for: "the list's keys") { $0.statusBar.contains("↑↓ move") }
        try await toy.terminal.press(.up, .enter)
        try await toy.terminal.wait(for: "Release checklist open, with its transcript") {
            $0.statusBar.contains("Release checklist") && $0.screen.contains("Is the checklist ready for the next release?")
        }
        // Going back draws Studio demo's transcript as it first drew, with no row laid out from the other channel.
        try await toy.terminal.press(Key("n", .alt))
        try await toy.terminal.wait(for: "Studio demo's transcript as it landed") { Toy.transcript(of: $0) == landing }
        #expect(try await toy.terminal.quit() == 0)
    }
}
