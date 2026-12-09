import Foundation
import Starling
import Testing

/// Shape a channel as a person would: create it, add an agent, edit its purpose in place, pin it, then archive it,
/// and see each reach the server and show in `toy`.
@Suite struct ShapeAChannel {
    @Test func createsAChannelAddsAnAgentEditsItsPurposeThenPinsAndArchivesIt() async throws {
        let server = try await DemoServer()
        // Wide enough that the overview docks, leading with the channel's purpose.
        let toy = try Toy([server.address], size: Size(columns: 200, rows: 50))
        try await toy.terminal.wait(for: "Needs your reply")

        try await toy.terminal.press(Key("n", .control))
        try await form(toy, "New Channel")
        try await toy.terminal.type("Garden")
        try await toy.terminal.press(.tab)
        try await toy.terminal.type("Grow a shared garden.")
        try await toy.terminal.press(.enter)
        try await toy.terminal.wait(for: "Garden open") { $0.statusBar.contains("Garden") }
        try await server.waitForCatalog("Garden, with its purpose") {
            $0.channel(named: "Garden")?.purpose == "Grow a shared garden."
        }

        try await toy.perform("Add Agent…")
        try await form(toy, "Add Agent")
        try await toy.terminal.type("Fern")
        try await toy.terminal.press(.tab)
        try await toy.terminal.type("Tends the beds.")
        try await toy.terminal.press(.enter)
        try await toy.terminal.wait(for: "Fern joining") { $0.screen.contains("Fern joined the channel") }
        try await server.waitForCatalog("Fern in Garden") {
            $0.members(of: "Garden").contains { $0.name == "Fern" && $0.role == "Tends the beds." }
        }

        try await toy.perform("Edit Channel…")
        try await form(toy, "Edit Channel")
        // ⌃U clears the purpose, which the form holds as one line however it wraps.
        try await toy.terminal.press(.tab)
        try await toy.terminal.press(Key("u", .control))
        try await toy.terminal.type("Grow a garden the whole team shares.")
        try await toy.terminal.press(.enter)
        // The form holds what was typed until it closes, so the purpose counts only once it has.
        try await toy.terminal.wait(for: "the new purpose leading the overview") {
            $0.screen.contains("Grow a garden the whole team shares.") && !$0.screen.contains("Edit Channel")
        }
        try await server.waitForCatalog("Garden's new purpose") {
            $0.channel(named: "Garden")?.purpose == "Grow a garden the whole team shares."
        }

        try await toy.perform("Pin Channel")
        try await server.waitForCatalog("Garden pinned") { $0.channel(named: "Garden")?.group == "pinned" }

        try await toy.perform("Archive Channel")
        try await server.waitForCatalog("Garden archived") { $0.channel(named: "Garden")?.group == "archived" }
        try await toy.terminal.wait(for: "both archived channels in the list") { $0.screen.contains("Archived 2") }
        #expect(try await toy.terminal.quit() == 0)
    }

    /// Waits for a form with its models loaded, since it sends a model with what's typed.
    private func form(_ toy: Toy, _ title: String) async throws {
        try await toy.terminal.wait(for: "the \(title) form, with its models") { screen in
            screen.screen.contains(title) && screen.screen.contains("⎋ cancel") && !screen.screen.contains("Loading…")
        }
    }
}
