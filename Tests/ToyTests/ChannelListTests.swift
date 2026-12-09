import Foundation
import Starling
import StarlingTesting
import Testing
import ToyBoxKit
@testable import Toy

@Suite(.timeLimit(.minutes(1)))
struct ChannelListTests {
    private func channel(_ name: String, group: Channel.Group? = nil, waiting: Bool = false) -> Channel {
        Channel(id: name.lowercased(), name: name, model: ModelConfiguration(provider: "codex", name: "gpt-5.5"),
                latestSequence: 3, seenThrough: 3, requestSequence: waiting ? 3 : nil, group: group,
                updatedAt: "2026-12-08T12:00:00Z")
    }

    private func live(_ catalog: ChannelCatalog) async throws -> ToyApp {
        let app = try ToyApp.scratch(FakeServer.host(FakeServer.server(named: "Studio"), catalog: catalog))
        await app.live(within: .seconds(10))
        return app
    }

    @Test func archivedStaysClosedUntilItsOpenedOrTheFilterMatchesInIt() async throws {
        let app = try await live(ChannelCatalog(lead: FakeServer.lead, channels: [
            channel("Plans", group: .pinned), channel("Recipes"), channel("Lisbon", group: .archived),
        ]))
        let server = try #require(ChannelList.sections(app.servers, open: nil).first)
        #expect(server.groups?.map(\.kind) == [.pinned, .recent, .archived])
        #expect(server.groups?.last?.count == 1)
        #expect(server.groups?.last?.rows.isEmpty == true)

        let opened = ChannelList.sections(app.servers, open: nil, openArchives: [server.id]).first?.groups?.last
        #expect(opened?.rows.map(\.channel.name) == ["Lisbon"])

        let filtered = ChannelList.sections(app.servers, open: nil, filter: "lis").first?.groups
        #expect(filtered?.map(\.kind) == [.archived])
        #expect(filtered?.first?.rows.map(\.channel.name) == ["Lisbon"])
    }

    /// Pinned keeps its heading even when every channel is pinned, so a pin that took is plain to see, and a server
    /// with nothing pinned heads nothing.
    @Test func pinnedIsHeadedWheneverAServerHasPinnedChannels() async throws {
        let pinned = try await live(ChannelCatalog(lead: FakeServer.lead, channels: [channel("Plans", group: .pinned)]))
        #expect(TestHost(size: Size(columns: 200, rows: 20)) { pinned.body }.screen.contains("Pinned"))
        let recent = try await live(ChannelCatalog(lead: FakeServer.lead, channels: [channel("Plans")]))
        #expect(!TestHost(size: Size(columns: 200, rows: 20)) { recent.body }.screen.contains("Recent"))
    }

    @Test func aFoldedServerShowsOnlyThatAChannelOutsideArchivedWaits() async throws {
        let quiet = try await live(ChannelCatalog(lead: FakeServer.lead, channels: [
            channel("Plans"), channel("Lisbon", group: .archived, waiting: true),
        ]))
        let id = try #require(quiet.servers.shown.first?.api.baseURL)
        let folded = try #require(ChannelList.sections(quiet.servers, open: nil, folded: [id]).first)
        #expect(folded.groups?.isEmpty == true)
        #expect(!folded.waits)

        let waiting = try await live(ChannelCatalog(lead: FakeServer.lead, channels: [channel("Plans", waiting: true)]))
        #expect(ChannelList.sections(waiting.servers, open: nil).first?.waits == true)
    }

    @Test func theTopBarsTotalsLeaveArchivedChannelsOut() async throws {
        let app = try await live(ChannelCatalog(
            lead: FakeServer.lead,
            channels: [channel("Plans", waiting: true), channel("Lisbon", group: .archived, waiting: true)],
            members: [ChannelAgent(id: "ada", name: "Ada", channelId: "plans"),
                      ChannelAgent(id: "bo", name: "Bo", channelId: "lisbon")],
            working: ["plans", "ada", "bo"]
        ))
        let totals = TopBar.Totals(app.servers, open: nil)
        #expect(totals.waiting == 1)
        #expect(totals.working == 2)
    }
}
