import Foundation
import Starling
import Testing

/// Write to the team and answer the lead's request in one key, and see each reach the server and come back in the
/// transcript, sent.
@Suite struct TalkToTheTeam {
    @Test func sendsAMessageThatReachesTheServerAndComesBack() async throws {
        let server = try await DemoServer()
        let toy = try Toy([server.address])
        try await writing(toy)
        try await toy.terminal.type("Hello from toy")
        try await toy.terminal.press(.enter)
        // The draft leaves the composer for the transcript as it sends.
        try await toy.terminal.wait(for: "the message in the transcript, sent") { screen in
            screen.screen.contains("Hello from toy") && screen.draft?.contains("Hello from toy") == false
                && !screen.screen.contains("Sending") && !screen.screen.contains("Not sent")
        }
        try await server.waitForMessage("Hello from toy", in: "studio-demo")
        #expect(try await toy.terminal.quit() == 0)
    }

    @Test func answersTheRequestWithAQuickReplyInOneKey() async throws {
        let server = try await DemoServer()
        let toy = try Toy([server.address])
        try await writing(toy)
        try await toy.terminal.press(Key("1"))
        try await toy.terminal.wait(for: "the request, replied") { $0.screen.contains("Replied") }
        try await server.waitForMessage("Near the entrance, so visitors can find it", in: "studio-demo")
        #expect(try await toy.terminal.quit() == 0)
    }

    /// Opens on the channel that waits on you, with the keyboard in its composer, so a person can type or press 1 at
    /// once.
    private func writing(_ toy: Toy) async throws {
        try await toy.terminal.wait(for: "the request, with the composer's keys") { screen in
            screen.screen.contains("Needs your reply") && screen.text(ofRow: screen.size.rows - 1).contains("⇧⏎ new line")
        }
    }
}
