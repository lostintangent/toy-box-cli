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
        let app = try await OverviewTests.app()
        let host = TestHost(size: Size(columns: 140, rows: 42), capabilities: ChannelListSnapshots.capabilities(.dark)) {
            app.body
        }
        host.press(Key("n", .control))
        try await models(app)
        host.type("Pricing page")
        try expectSnapshot(host.svg(), named: "manage-new-channel-140-dark")
    }

    /// Add Agent at 96 in light, with a name another agent has, which ToyBoxKit says why, so it can't be sent.
    @Test func addAgentWithANameTaken() async throws {
        let app = try await OverviewTests.app()
        let host = TestHost(size: Size(columns: 96, rows: 40), colorScheme: .light,
                            capabilities: ChannelListSnapshots.capabilities(.light)) { app.body }
        host.press(Key("o", .control))
        host.advance(by: .milliseconds(200))
        app.overview.cursor = .addAgent
        host.press(Key(.enter))
        try await models(app)
        host.type("Iris")
        #expect(host.screen.contains("Another agent is already mentioned as @iris."))
        #expect(!app.management.canSend(app: app))
        try expectSnapshot(host.svg(), named: "manage-add-agent-96-light")
    }

    /// Enter on an agent opens their actions under their row, and each action's key does it from the menu or the row.
    @Test func anAgentsActions() async throws {
        let app = try await OverviewTests.app()
        let host = TestHost(size: Size(columns: 200, rows: 50), capabilities: ChannelListSnapshots.capabilities(.dark)) {
            app.body
        }
        host.press(Key("o", .control))
        host.press(Key("j"))
        #expect(app.overview.cursor == .agent("ada"))
        host.press(Key(.enter))
        #expect(host.screen.contains("Remove Agent…"))
        try expectSnapshot(host.svg(), named: "manage-actions-200-dark")
        host.press(Key("e"))
        try await models(app)
        #expect(host.screen.contains("Edit Ada"))
        #expect(app.management.name.text == "Ada")
        host.press(Key(.escape))
        #expect(app.management.flow == nil)
        #expect(app.focus.current == .overview)
    }

    /// Removing an agent asks first, in the Mac's words, and Esc leaves them in the channel.
    @Test func removingAnAgentAsksFirst() async throws {
        let app = try await OverviewTests.app()
        let host = TestHost(size: Size(columns: 58, rows: 34), capabilities: ChannelListSnapshots.capabilities(.dark)) {
            app.body
        }
        host.press(Key("o", .control))
        host.advance(by: .milliseconds(200))
        host.press(Key("j"))
        host.press(Key("d"))
        #expect(host.screen.contains("Remove Ada?"))
        try expectSnapshot(host.svg(), named: "manage-remove-58-dark")
        host.press(Key(.escape))
        #expect(app.management.flow == nil)
        #expect(app.transcript?.store.roster.contains { $0.id == "ada" } == true)
        // The overview asked, so it has the keyboard again.
        #expect(app.focus.current == .overview)
    }

    /// New Channel sends once and opens the channel it made.
    @Test func newChannelOpensWhatItMade() async throws {
        let app = try await OverviewTests.app()
        let host = TestHost(size: Size(columns: 140, rows: 42)) { app.body }
        let before = LaunchSiteAnswers.created
        host.press(Key("n", .control))
        try await models(app)
        host.type("Pricing page")
        host.press(Key(.enter))
        host.press(Key(.enter))
        for await opened in Observations({ app.openChannel?.channelID == "pricing-page" }) where opened { break }
        #expect(LaunchSiteAnswers.created == before + 1)
        #expect(app.management.flow == nil)
    }

    /// Waits for the open form's models to load.
    private func models(_ app: ToyApp) async throws {
        let management = app.management
        for await loaded in Observations({ management.models != nil || management.modelsError != nil }) where loaded {
            break
        }
    }
}
