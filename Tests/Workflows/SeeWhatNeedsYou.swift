import Starling
import Testing

/// Open `toy` and land on the channel that needs you most, with what needs you in the list and the totals in the top
/// bar, then move through the list and back to what needs you.
@Suite struct SeeWhatNeedsYou {
    @Test func opensOnTheChannelWaitingForYouWithTheTotalsAbove() async throws {
        let server = try await DemoServer()
        let toy = try Toy([server.address])
        try await toy.terminal.wait(for: "Studio demo open, with the totals") { screen in
            let topBar = screen.text(ofRow: 0)
            return topBar.contains("Studio demo") && topBar.contains("? 1 needs you")
        }
        #expect(try await toy.terminal.quit() == 0)
    }

    @Test func opensAnotherChannelFromTheListThenGoesBackToWhatNeedsYou() async throws {
        let server = try await DemoServer()
        let toy = try Toy([server.address])
        try await toy.terminal.wait(for: "Studio demo open") { $0.text(ofRow: 0).contains("Studio demo") }
        // ⌃B gives the docked list the keyboard from the composer.
        try await toy.terminal.press(Key("b", .control))
        try await toy.terminal.wait(for: "the list's keys") { $0.text(ofRow: $0.size.rows - 1).contains("↑↓ move") }
        try await toy.terminal.press(.up, .enter)
        try await toy.terminal.wait(for: "Release checklist open") { $0.text(ofRow: 0).contains("Release checklist") }
        try await toy.terminal.press(Key("n", .alt))
        try await toy.terminal.wait(for: "Studio demo open again") { $0.text(ofRow: 0).contains("Studio demo") }
        #expect(try await toy.terminal.quit() == 0)
    }
}
