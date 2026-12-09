import Foundation
import Starling
import Testing

/// Shape a channel through the palette, as a person would: edit its purpose in place, pin it, then archive it, and see
/// each reach the server and show in `toy`.
@Suite struct ShapeAChannel {
    @Test func editsThePurposeThenPinsAndArchivesTheChannel() async throws {
        let server = try await DemoServer()
        let toy = try Toy([server.address])
        try await toy.terminal.wait(for: "Needs your reply")

        try await toy.perform("Edit Channel…")
        try await toy.terminal.wait(for: "the channel's form") { $0.screen.contains("Edit Channel") }
        // ⌃U clears the purpose, which the form holds as one line however it wraps.
        try await toy.terminal.press(.tab)
        try await toy.terminal.press(Key("u", .control))
        try await toy.terminal.type("Grow a shared garden.")
        try await toy.terminal.press(.enter)
        try await toy.terminal.wait(for: "the new purpose in the top bar") { $0.text(ofRow: 0).contains("Grow a shared garden.") }
        try await server.waitForChannel("studio-demo", "its new purpose") { $0.purpose == "Grow a shared garden." }

        try await toy.perform("Pin Channel")
        try await server.waitForChannel("studio-demo", "pinned") { $0.group == "pinned" }

        try await toy.perform("Archive Channel")
        try await server.waitForChannel("studio-demo", "archived") { $0.group == "archived" }
        try await toy.terminal.wait(for: "both archived channels in the list") { $0.screen.contains("Archived 2") }
        #expect(try await toy.terminal.quit() == 0)
    }
}
