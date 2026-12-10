import Foundation
import Starling
import StarlingTesting
import Testing
@testable import Toy

@Suite(.timeLimit(.minutes(1)))
struct HoverTests {
    /// The channel under the pointer lights a step past the panel, across both its lines, and a quiet control turns to
    /// ink, while the composer's field, which the pointer only crosses, doesn't light. A pane's edge takes the accent.
    @Test func whatThePointerIsOverLights() async throws {
        let app = try await Studio.app()
        let host = TestHost(size: Size(columns: 140, rows: 40), playing: .dark) { app.body }
        app.focus.current = .composer
        let rows = host.screen.split(separator: "\n", omittingEmptySubsequences: false)
        let bugBash = try #require(rows.firstIndex { $0.contains("Bug bash") })
        let before = host.svg()
        host.move(to: Point(column: 10, row: bugBash))
        let lit = host.svg()
        #expect(lit != before)
        host.move(to: Point(column: 12, row: bugBash + 1))
        #expect(host.svg() == lit)

        let field = try #require(rows.firstIndex { $0.contains("Reply to Lead") })
        host.move(to: Point(column: 60, row: field))
        #expect(host.svg() == before)

        // A docked pane's edge takes the accent under the pointer, as it does while dragged, and lets it go after.
        let edge = Point(column: Panes(columns: 140, widths: app.widths).channelList - 1, row: 10)
        let rule = host.terminal.style(at: edge).foreground
        host.move(to: edge)
        #expect(host.terminal.style(at: edge).foreground != rule)
        host.move(to: Point(column: 60, row: field))
        #expect(host.terminal.style(at: edge).foreground == rule)
    }

    /// In Ghostty, a pane's edge shows the resize pointer, and the terminal's own comes back off it.
    @Test func aPanesEdgeShowsTheResizePointer() async throws {
        let app = try await Studio.app()
        let host = TestHost(size: Size(columns: 140, rows: 40), reduceMotion: true,
                            capabilities: Capabilities(colorDepth: .truecolor, name: "ghostty 1.4.0"),
                            rendersBytes: true) { app.body }
        let edge = Point(column: Panes(columns: 140, widths: app.widths).channelList - 1, row: 10)
        host.move(to: edge)
        #expect(host.terminal.pointerShape == "ew-resize")
        host.move(to: Point(column: 60, row: 10))
        #expect(host.terminal.pointerShape == "")
    }

    /// In the palette and a message's menu, the selection follows the pointer, so there's one highlight.
    @Test func thePalettesSelectionFollowsThePointer() async throws {
        let app = try await Studio.app()
        let host = TestHost(size: Size(columns: 140, rows: 40), playing: .dark) { app.body }
        host.press(Key("k", .control))
        let rows = host.screen.split(separator: "\n", omittingEmptySubsequences: false)
        let find = try #require(rows.firstIndex { $0.contains("Find…") })
        host.move(to: Point(column: 50, row: find))
        host.press(.enter)
        #expect(app.transcript?.find.isPresented == true)
    }
}
