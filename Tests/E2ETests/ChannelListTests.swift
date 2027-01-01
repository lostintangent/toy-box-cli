import Starling
import StarlingTesting
import Testing

/// The channel list as a person meets it on opening `toy`.
@Suite struct ChannelListTests {
    /// toy lands on the channel that needs you, with the Inbox in the status bar. Another channel opens from the list,
    /// and going back draws the first as it landed, with no row laid out from the other channel. Landing read it, so
    /// its New line is gone, as in the other clients, and the rows above drop into its place.
    @Test func opensOnTheChannelThatNeedsYouThenSwitchesToAnotherAndBack() async throws {
        let server = try await DemoServer()
        let toy = try Toy([server.address])
        // The request's two pictures hold their cells while they load and draw in them as each arrives, side by side.
        // Ada's preview has no size, so its name stands in until it's in, in whichever order they arrive. Once all
        // three are in, the transcript holds still.
        let landing = Toy.transcript(of: try await toy.terminal.wait(for: "Studio demo, with the Inbox and its pictures") {
            let transcript = Toy.transcript(of: $0)
            return $0.statusBar.contains("Studio demo") && $0.statusBar.contains("? Inbox")
                && transcript.contains { $0.contains(/▀+ +▀+/) }
                && transcript.contains { $0.contains("Messages and reconnects now use") }
                && !transcript.contains { $0.contains("workshop preview.png") }
        })
        // From the composer, Esc browses the messages and ← gives the docked list the keyboard.
        try await toy.terminal.press(.escape, .left)
        try await toy.terminal.wait(for: "the list's keys") { $0.statusBar.contains("↑↓ move") }
        try await toy.terminal.press(.up, .enter)
        try await toy.terminal.wait(for: "Release checklist open, with its transcript") {
            $0.statusBar.contains("Release checklist") && $0.screen.contains("Is the checklist ready for the next release?")
        }
        // The rows it landed on, from its first, without New, which is a rule and a blank row.
        let first = try #require(landing.firstIndex { !$0.isEmpty })
        let new = try #require(landing.firstIndex { $0.hasSuffix("─ New") })
        let read = Array(landing[first..<new] + landing[(new + 2)...])
        try await toy.terminal.press(Key("n", .alt))
        do {
            try await toy.terminal.wait(for: "Studio demo's transcript as it landed, read") {
                Array(Toy.transcript(of: $0).suffix(read.count)) == read
            }
        } catch {
            Issue.record("Studio demo landed on:\n\(landing.joined(separator: "\n"))")
            throw error
        }
        #expect(try await toy.terminal.quit() == 0)
    }

    /// A row's inbox reads what's for you without opening the channel. Space on Release checklist opens its inbox
    /// beside the list with the lead's newest updates, ↑ moves onto the newest, and Enter reads through it, so the
    /// server reads the channel, the inbox closes as it empties, and the row's dot goes.
    @Test func aRowsInboxReadsWhatsForYouWithoutOpeningTheChannel() async throws {
        let server = try await DemoServer(fillsInboxes: true)
        let toy = try Toy([server.address])
        try await toy.terminal.wait(for: "Studio demo, with the Inbox and the composer's keys") {
            $0.statusBar.contains("Studio demo") && $0.statusBar.contains("? Inbox") && $0.statusBar.contains("⌃G editor")
        }
        // Several requests are open, so a quick reply joins your reply rather than sending.
        try await toy.terminal.wait(for: "the open requests' joining quick replies") { $0.screen.contains("+ ") }
        try await toy.terminal.press(.escape, .left)
        try await toy.terminal.wait(for: "the list's keys") { $0.statusBar.contains("↑↓ move") }
        // Release checklist is pinned, so it heads the list, just above Studio demo, with its name cut short.
        @Sendable func row(_ name: String, in screen: TestTerminal) -> [Substring] {
            let lines = screen.screen.split(separator: "\n", omittingEmptySubsequences: false)
            guard let index = lines.firstIndex(where: { $0.contains(name) }), index + 1 < lines.count else { return [] }
            return [lines[index], lines[index + 1]]
        }
        try await toy.terminal.press(.up)
        try await toy.terminal.wait(for: "the list's cursor on Release checklist") {
            row("Release c", in: $0).first?.hasPrefix("▌") == true
        }
        try await toy.terminal.press(Key(" "))
        try await toy.terminal.wait(for: "Release checklist's inbox, with its reply") {
            $0.screen.contains("Step 7 of 7 is done.") && $0.screen.contains("› Message the team")
                && $0.statusBar.contains("↑ messages")
        }
        try await toy.terminal.press(.up, .enter)
        try await toy.terminal.wait(for: "Release checklist's inbox closed, its dot gone") {
            !$0.screen.contains("Step 7 of 7 is done.") && row("Release c", in: $0).last?.contains("•") == false
        }
        try await server.waitForCatalog("Release checklist read through its newest") {
            $0.channel(named: "Release checklist")?.seenThrough == 8
        }
        #expect(try await toy.terminal.quit() == 0)
    }
}
