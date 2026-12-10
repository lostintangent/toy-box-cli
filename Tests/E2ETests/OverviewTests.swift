import Starling
import Testing

/// The overview, and the reader it leads to.
@Suite struct OverviewTests {
    /// Wide enough to dock, the overview shows the channel's purpose, who's working and the tasks beside the
    /// transcript. An artifact opens from the palette in the reader, in the transcript's place, and Esc goes back.
    @Test func showsThePurposeTeamAndTasksThenReadsAnArtifact() async throws {
        let server = try await DemoServer()
        let toy = try Toy([server.address], size: Size(columns: 200, rows: 50))
        try await toy.terminal.wait(for: "the overview docked beside the transcript") { screen in
            screen.screen.contains("Build a welcoming workshop") && screen.screen.contains("Team members")
                && screen.screen.contains("Task list") && screen.screen.contains("Needs your reply")
        }

        try await toy.perform("Workshop plan")
        try await toy.terminal.wait(for: "the artifact in the reader") { screen in
            screen.screen.contains("This public Channel artifact is part of the canonical client fixture.")
                && screen.statusBar.contains("⎋ back")
        }
        try await toy.terminal.press(.escape)
        try await toy.terminal.wait(for: "the transcript again") { screen in
            screen.screen.contains("Needs your reply") && !screen.screen.contains("canonical client fixture")
        }
        #expect(try await toy.terminal.quit() == 0)
    }
}
