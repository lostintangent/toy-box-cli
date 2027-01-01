import Foundation
import Starling
import StarlingTesting
import Testing
import ToyBoxClient
import ToyBoxKit
@testable import Toy

/// The terminal's tab while `toy` runs: its title and progress follow the Inbox and the open channel, and a new
/// request or finished tasks notify once, only while you're away, in ToyBoxKit's words.
@Suite(.timeLimit(.minutes(1)))
struct TabTests {
    /// Launch site is open while Ada and Iris work in it, and two channels wait on you. The title wears the Inbox's
    /// mark and counts the channels it holds, which leave out the open channel's messages but not its request.
    @Test func theTitleMarksTheInboxAndCountsItsChannels() async throws {
        let app = try await Studio.app()
        let host = TestHost(size: Size(columns: 140, rows: 40), reduceMotion: true,
                            capabilities: Capabilities(progressReports: true, colorDepth: .truecolor)) { app.body }
        #expect(host.terminal.title == "? 4 · Launch site")
        #expect(host.terminal.showsProgress)

        app.open(try #require(app.servers.catalogs.first?.target("weekly-digest")))
        host.update()
        #expect(host.terminal.title == "? 3 · Weekly digest")
        #expect(!host.terminal.showsProgress)
    }

    @Test func aRequestOrFinishedTasksNotifyOnceWhileYouAreAway() async throws {
        func channel(_ id: String, _ name: String, latest: Int = 3, seen: Int = 3, completed: Int? = nil,
                     request: (sequence: Int, text: String)? = nil) -> Channel {
            Channel(id: id, name: name, model: ModelConfiguration(provider: "codex", name: "gpt-5.5"),
                    latestSequence: latest, seenThrough: seen, completedSequence: completed, requestSequence: request?.sequence,
                    inbox: request.map {
                        [ChannelMessage(id: "message-\($0.sequence)", sequence: $0.sequence, timestamp: "2026-12-08T12:00:00Z",
                                        sender: .agent(id), content: .text($0.text), request: true)]
                    } ?? [], updatedAt: "2026-12-08T12:00:00Z")
        }
        func catalog(_ channels: Channel...) -> ChannelCatalog { ChannelCatalog(lead: FakeServer.lead, channels: channels) }
        let address = FakeServer.host(FakeServer.server(named: "Studio"), catalog: catalog(
            channel("launch", "Launch site"), channel("lisbon", "Trip to Lisbon", request: (3, "Which week?"))))
        let app = try ToyApp.scratch(address)
        let host = TestHost(size: Size(columns: 96, rows: 30), reduceMotion: true,
                            capabilities: Capabilities(notifications: .osc777, colorDepth: .truecolor)) { app.body }
        let catalogs = app.servers.catalogs
        func milestones(_ channels: [Channel]) -> Set<String> {
            Set(channels.map { "\($0.id) \($0.name) \($0.requestSequence ?? 0) \($0.completedSequence ?? 0) \($0.seenThrough)" })
        }
        // The policy runs once a frame has seen the catalog, and what it adds posts with the frame after.
        func arrive(_ next: ChannelCatalog) async {
            FakeServer.update(next, on: address)
            let expected = milestones(next.channels)
            for await arrived in Observations({ milestones(catalogs.first?.channels ?? []) == expected }) where arrived { break }
            host.update()
            host.update()
        }

        // What the first catalog holds is old news, even when it arrives while you're away.
        host.setFocused(false)
        await app.live(within: .seconds(10))
        host.update()
        host.update()
        #expect(Tab.title(app) == "? 1 · toy")
        #expect(host.terminal.notifications.isEmpty)

        // While you're away, Launch site's lead asks and Lisbon's tasks finish past what you've read.
        let away = catalog(channel("launch", "Launch site", latest: 5, request: (5, "Ship A or B?\n\nA leads with\u{1b}]2;the headline.")),
                           channel("lisbon", "Trip to\nLisbon", latest: 5, completed: 5))
        await arrive(away)
        #expect(host.terminal.notifications.map { "\($0.title): \($0.body)" } == [
            "Launch site: Ship A or B? A leads with ]2;the headline.",
            "Trip to Lisbon: All tasks completed",
        ])

        // Nothing new says nothing. An answered request and tasks you've read leave, as the Mac withdraws them.
        await arrive(catalog(channel("launch", "Launch site", latest: 5, request: (5, "Ship A or B?")),
                             channel("lisbon", "Trip to\nLisbon", latest: 5, completed: 5), channel("bugs", "Bug bash")))
        #expect(app.notifications.pending.count == 2)
        await arrive(catalog(channel("launch", "Launch site", latest: 6),
                             channel("lisbon", "Trip to\nLisbon", latest: 5, seen: 5, completed: 5), channel("bugs", "Bug bash")))
        #expect(app.notifications.pending.isEmpty)

        // What arrives while you're looking never notifies, even once you look away.
        host.setFocused(true)
        await arrive(catalog(channel("launch", "Launch site", latest: 7, request: (7, "And the footer?"))))
        host.setFocused(false)
        host.update()
        #expect(host.terminal.notifications.count == 2)
    }
}
