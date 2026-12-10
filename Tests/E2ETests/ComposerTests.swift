import Foundation
import Starling
import Testing

/// The composer, answering the lead and writing to the team.
@Suite struct ComposerTests {
    /// toy opens with the keyboard in the composer, so 1 answers the lead's request with its first quick reply, then a
    /// message typed and sent reaches the server and shows in the transcript, sent.
    @Test func answersTheRequestInOneKeyThenSendsAMessage() async throws {
        let server = try await DemoServer()
        let toy = try Toy([server.address])
        try await toy.terminal.wait(for: "the request, with the composer's keys") { screen in
            screen.screen.contains("Needs your reply") && screen.statusBar.contains("⌃G editor")
        }
        try await toy.terminal.press(Key("1"))
        try await toy.terminal.wait(for: "the request, replied") { $0.screen.contains("Replied") }
        try await server.waitForMessage("Near the entrance, so visitors can find it", in: "studio-demo")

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
}
