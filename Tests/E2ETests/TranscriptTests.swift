import Starling
import StarlingTesting
import Testing

/// The transcript of a busy channel, read as a person catches up.
@Suite struct TranscriptTests {
    /// It opens at the New line, the wheel scrolls back over what was read, Page Up pages back past what the server
    /// first sent, and ⌃J jumps back to the latest.
    @Test func opensAtTheNewLineThenScrollsAndPagesBackAndJumpsToTheLatest() async throws {
        let server = try await DemoServer(.history)
        let toy = try Toy([server.address])
        // The history's last 30 messages are unread, and the first of them follows the New line.
        var screen = try await toy.terminal.wait(for: "the New line over the first unread message") {
            $0.screen.contains("New") && $0.screen.contains("History message 451:")
        }

        // The wheel scrolls back over what was read, while the pill to the latest shows.
        screen = try await move(toy.terminal, from: screen, until: "History message 440:") {
            try await toy.terminal.scroll(.up, at: "History message")
        }
        // The server holds the last 100 messages, so message 350 shows only once toy pages back.
        screen = try await move(toy.terminal, from: screen, until: "History message 350:") {
            try await toy.terminal.press(.pageUp)
        }

        try await toy.terminal.press(Key("j", .control))
        try await toy.terminal.wait(for: "the request at the latest message") {
            $0.screen.contains("Please confirm the history review.")
        }
        #expect(try await toy.terminal.quit() == 0)
    }

    /// Moves the transcript a step at a time until it shows `text`, waiting for each step to move it.
    private func move(_ terminal: PseudoTerminal, from screen: String, until text: String,
                      by step: () async throws -> Void) async throws -> String {
        var screen = screen
        for _ in 0..<60 where !screen.contains(text) {
            try await step()
            screen = try await terminal.wait(for: "the transcript to move toward “\(text)”") { [screen] in
                withoutSpinners($0.screen) != withoutSpinners(screen)
            }
        }
        #expect(screen.contains(text))
        return screen
    }
}

/// The screen's text without its spinners, which turn on their own.
func withoutSpinners(_ text: String) -> String {
    String(text.unicodeScalars.filter { !(0x2800...0x28FF).contains($0.value) }.map(Character.init))
}
