import Starling
import Testing

/// `toy` at 58 columns, as over SSH from a phone or in a split beside an editor: the transcript fills the width, and
/// the channel list comes and goes as a drawer.
@Suite struct Anywhere {
    @Test func fillsTheWidthWithTheTranscriptAndBringsTheListAsADrawer() async throws {
        let server = try DemoServer()
        let toy = try Toy([server.address], size: Size(columns: 58, rows: 30))
        try await toy.terminal.wait(for: "Studio demo open") { $0.text(ofRow: 0).contains("Studio demo") }
        try await toy.terminal.press(.escape)
        try await toy.terminal.wait(for: "the request across the width, with no list") { screen in
            !screen.screen.contains("Channels") && screen.screen.contains("Needs your reply")
                && screen.screen.contains("Where should the shared library sit")
        }

        try await toy.terminal.press(Key("b", .control))
        try await toy.terminal.wait(for: "the list as a drawer") { $0.screen.contains("Channels") }
        try await toy.terminal.press(.up, .enter)
        try await toy.terminal.wait(for: "Release checklist open") { $0.text(ofRow: 0).contains("Release checklist") }
        #expect(try await toy.terminal.quit() == 0)
    }
}
