import Foundation
import Starling
import StarlingTesting
import Testing
import ToyBoxKit
@testable import Toy

/// Managing Launch site as design.md draws it: New Channel and Add Agent's form, a row's actions in the overview, and
/// asking before removing an agent.
@Suite(.timeLimit(.minutes(1)))
struct ManagementTests {
    /// New Channel with a name typed, in dark at 140.
    @Test func newChannel() async throws {
        let app = try await Studio.busyApp()
        let host = TestHost(size: Size(columns: 140, rows: 42), playing: .dark) {
            app.body
        }
        host.press(Key("n", .control))
        try await models(app)
        host.type("Pricing page")
        // Once the frame under the panel has dimmed.
        host.advance(by: .milliseconds(120))
        try expectSnapshot(host.svg(), named: "manage-new-channel-140-dark")
    }

    /// Add Agent at 96 in light, with a name another agent has, which ToyBoxKit says why, so it can't be sent.
    @Test func addAgentWithANameTaken() async throws {
        let app = try await Studio.busyApp()
        let host = TestHost(size: Size(columns: 96, rows: 40), playing: .light) { app.body }
        host.press(Key("o", .control))
        host.advance(by: .milliseconds(200))
        app.overview.cursor = .addAgent
        host.press(Key(.enter))
        try await models(app)
        host.type("Iris")
        #expect(host.screen.contains("Another agent is already mentioned as @iris."))
        #expect(!app.management.canSend(app: app))
        // Once the frame under the panel has dimmed.
        host.advance(by: .milliseconds(120))
        try expectSnapshot(host.svg(), named: "manage-add-agent-96-light")
    }

    /// Enter on an agent opens their actions under their row, and each action's key does it from the menu or the row.
    @Test func anAgentsActions() async throws {
        let app = try await Studio.busyApp()
        let host = TestHost(size: Size(columns: 200, rows: 50), playing: .dark) {
            app.body
        }
        host.moveToTheOverview()
        host.press(Key("j"))
        #expect(app.overview.cursor == .agent("ada"))
        host.press(Key(.enter))
        #expect(host.screen.contains("Remove Agent…"))
        try expectSnapshot(host.svg(), named: "manage-actions-200-dark")
        host.press(Key("e"))
        try await models(app)
        #expect(host.screen.contains("Edit Ada"))
        #expect(app.management.name == "Ada")
        host.press(Key(.escape))
        #expect(app.management.flow == nil)
        #expect(app.focus.current == .overview)
    }

    /// Removing an agent asks first, in the Mac's words, and Esc leaves them in the channel.
    @Test func removingAnAgentAsksFirst() async throws {
        let app = try await Studio.busyApp()
        let host = TestHost(size: Size(columns: 58, rows: 34), playing: .dark) {
            app.body
        }
        host.press(Key("o", .control))
        host.advance(by: .milliseconds(200))
        host.press(Key("j"))
        host.press(Key("d"))
        #expect(host.screen.contains("Remove Ada?"))
        // Once the frame under the panel has dimmed.
        host.advance(by: .milliseconds(120))
        try expectSnapshot(host.svg(), named: "manage-remove-58-dark")
        host.press(Key(.escape))
        #expect(app.management.flow == nil)
        #expect(app.transcript?.store.roster.contains { $0.id == "ada" } == true)
        // The overview asked, so it has the keyboard again.
        #expect(app.focus.current == .overview)
    }

    /// New Channel sends once and opens the channel it made.
    @Test func newChannelOpensWhatItMade() async throws {
        let app = try await Studio.busyApp()
        let host = TestHost(size: Size(columns: 140, rows: 42), reduceMotion: true) { app.body }
        let server = try #require(app.servers.catalogs.first?.api.baseURL.absoluteString)
        host.press(Key("n", .control))
        try await models(app)
        host.type("Pricing page")
        host.press(Key(.enter))
        host.press(Key(.enter))
        for await opened in Observations({ app.openChannel?.channelID == "pricing-page" }) where opened { break }
        #expect(FakeServer.created(on: server) == 1)
        #expect(app.management.flow == nil)
    }

    /// The model's pickers change the model the form sends: → steps to the next model, whose rows replace the last
    /// one's, ← steps its reasoning, and the menu chooses the one typed, naming each model's provider, since two can
    /// offer one model.
    @Test func thePickersChooseTheModel() async throws {
        let app = try await Studio.busyApp()
        let host = TestHost(size: Size(columns: 140, rows: 42), reduceMotion: true) { app.body }
        let management = app.management
        host.press(Key("n", .control))
        try await models(app)
        host.press(Key(.tab))
        host.press(Key(.tab))
        host.press(Key(.right))
        #expect(management.model?.name == "claude-sonnet-5.5")
        #expect(!host.screen.contains("Context"))
        host.press(Key(.tab))
        host.press(Key(.left))
        #expect(management.model?.options["reasoningEffort"]?.string == "low")
        host.press(Key(.up))
        host.press(Key(" "))
        host.type("opus")
        #expect(host.screen.contains("Claude Opus 5.5 · GitHub Copilot"))
        #expect(host.screen.contains("Claude Opus 5.5 · Claude Code"))
        host.press(Key(.enter))
        #expect(management.model?.name == "claude-opus-5.5")
        #expect(management.model?.provider == "copilot")
    }

    /// Waits for the open form's models to load.
    private func models(_ app: ToyApp) async throws {
        let management = app.management
        for await loaded in Observations({ management.models != nil || management.modelsError != nil }) where loaded {
            break
        }
    }
}
