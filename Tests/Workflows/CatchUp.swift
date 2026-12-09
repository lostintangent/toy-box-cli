import Starling
import Testing

/// Open a busy channel at its New line, read it, page back through its history, and jump back to the latest.
@Suite struct CatchUp {
    @Test func opensAtTheNewLineThenPagesBackThroughHistoryAndJumpsToTheLatest() async throws {
        let server = try DemoServer(.history)
        let toy = try Toy([server.address])
        // The history's last 30 messages are unread, and the first of them follows the New line.
        var screen = try await toy.terminal.wait(for: "the New line over the first unread message") {
            $0.screen.contains("New") && $0.screen.contains("History message 451:")
        }

        // The server holds the last 100 messages, so message 350 shows only once toy pages back.
        for _ in 0..<60 where !screen.contains("History message 350:") {
            try await toy.terminal.press(.pageUp)
            screen = try await toy.terminal.wait(for: "the transcript to move") { [screen] in
                withoutSpinners($0.screen) != withoutSpinners(screen)
            }
        }
        #expect(screen.contains("History message 350:"))

        try await toy.terminal.press(Key("j", .control))
        try await toy.terminal.wait(for: "the request at the latest message") {
            $0.screen.contains("Please confirm the history review.")
        }
        #expect(try await toy.terminal.quit() == 0)
    }
}

/// The screen's text without its spinners, which turn on their own.
func withoutSpinners(_ text: String) -> String {
    String(text.unicodeScalars.filter { !(0x2800...0x28FF).contains($0.value) }.map(Character.init))
}
