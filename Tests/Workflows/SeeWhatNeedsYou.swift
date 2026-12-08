import Testing

/// Open `toy` and land on the channel that needs you most, with what needs you in the list and the totals in the top
/// bar, then move through the list and back to what needs you.
@Suite struct SeeWhatNeedsYou {
    @Test func opensOnTheChannelWaitingForYouWithTheTotalsAbove() async throws {
        let server = try DemoServer()
        let toy = try PseudoTerminal([server.address])
        try await toy.wait(for: "Studio demo open, with the totals") { screen in
            let topBar = screen.text(ofRow: 0)
            return topBar.contains("Studio demo") && topBar.contains("? 1 needs you")
        }
        #expect(try await toy.quit() == 0)
    }

    @Test func opensAnotherChannelFromTheListThenGoesBackToWhatNeedsYou() async throws {
        let server = try DemoServer()
        let toy = try PseudoTerminal([server.address])
        try await toy.wait(for: "Studio demo open") { $0.text(ofRow: 0).contains("Studio demo") }
        try await toy.press(.up, .enter)
        try await toy.wait(for: "Release checklist open") { $0.text(ofRow: 0).contains("Release checklist") }
        try await toy.press(.alt("n"))
        try await toy.wait(for: "Studio demo open again") { $0.text(ofRow: 0).contains("Studio demo") }
        #expect(try await toy.quit() == 0)
    }
}
