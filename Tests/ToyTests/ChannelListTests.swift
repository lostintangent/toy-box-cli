import Foundation
import Starling
import StarlingTesting
import Testing
import ToyBoxClient
import ToyBoxKit
@testable import Toy

@Suite(.timeLimit(.minutes(1)))
struct ChannelListTests {
    /// A channel read through its 3rd message, with a request after it while it's `waiting`, or a message for you
    /// while it's `unread`.
    private func channel(_ name: String, group: Channel.Group? = nil, waiting: Bool = false, unread: Bool = false) -> Channel {
        let message = ChannelMessage(id: "message-4", sequence: 4, timestamp: "2026-12-08T12:00:00Z",
                                     sender: .agent(name.lowercased()), content: .text("Which week?"),
                                     request: waiting ? true : nil)
        return Channel(id: name.lowercased(), name: name, model: ModelConfiguration(provider: "codex", name: "gpt-5.5"),
                       latestSequence: waiting || unread ? 4 : 3, seenThrough: 3, requestSequence: waiting ? 4 : nil,
                       inbox: waiting || unread ? [message] : [], group: group, updatedAt: "2026-12-08T12:00:00Z")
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

    /// A pinned channel leads the list with a pin before its time, and no heading names Pinned or Recent.
    @Test func aPinnedChannelLeadsWithAPin() async throws {
        let app = try await live(ChannelCatalog(lead: FakeServer.lead, channels: [channel("Recipes"),
                                                                                   channel("Plans", group: .pinned)]))
        let screen = TestHost(size: Size(columns: 200, rows: 20), reduceMotion: true) { app.body }.screen
        let plans = try #require(screen.split(separator: "\n").firstIndex { $0.contains("Plans") })
        let recipes = try #require(screen.split(separator: "\n").firstIndex { $0.contains("Recipes") })
        #expect(plans < recipes)
        #expect(screen.split(separator: "\n")[plans].contains(Glyphs.pin))
        #expect(!screen.split(separator: "\n")[recipes].contains(Glyphs.pin))
        #expect(!screen.contains("Pinned") && !screen.contains("Recent"))
    }

    /// A right-click on a channel opens the Mac's sidebar actions for it at the pointer, set apart before Delete,
    /// without opening the channel, moving the cursor or taking the keyboard, and keeps its row lit while it's open.
    /// Pin Channel pins it.
    @Test func aRightClickOnAChannelOffersItsActions() async throws {
        let app = try await Studio.app()
        let host = TestHost(size: Size(columns: 140, rows: 40), playing: .dark) { app.body }
        let (focus, cursor) = (app.focus.current, app.channelList.cursor)
        host.click(at: try #require(host.point(of: "Recipe box")), button: .right)
        #expect(host.screen.contains("Pin Channel"))
        #expect(host.screen.contains("Archive Channel"))
        #expect(host.screen.contains("Delete Channel…"))
        #expect(app.openChannel?.channelID == "launch-site")
        #expect(app.focus.current == focus && app.channelList.cursor == cursor)
        #expect(host.statusBar.contains("choose"))
        try expectSnapshot(host.svg(), named: "channel-menu-140-dark")
        host.click(at: try #require(host.point(of: "Pin Channel")))
        #expect(!host.screen.contains("Pin Channel"))
        let catalog = try #require(app.servers.catalogs.first)
        for await group in Observations({ catalog.channels.first { $0.id == "recipe-box" }?.group }) where group == .pinned {
            break
        }
    }

    /// Mark as Read leads a channel's menu, set apart, while it has something to clear, and reads the whole channel,
    /// so its dot goes at once. A quiet channel's menu leaves it out.
    @Test func markAsReadLeadsTheMenuOfAChannelWithSomethingToClear() async throws {
        let app = try await Studio.app()
        let host = TestHost(size: Size(columns: 140, rows: 40), playing: .dark) { app.body }
        host.click(at: try #require(host.point(of: "Recipe box")), button: .right)
        #expect(!host.screen.contains("Mark as Read"))
        host.press(.escape)
        host.click(at: try #require(host.point(of: "Weekly digest")), button: .right)
        let lines = host.screen.split(separator: "\n", omittingEmptySubsequences: false)
        let read = try #require(lines.firstIndex { $0.contains("Mark as Read") })
        #expect(lines[read + 1].contains("───"))
        #expect(lines[read + 2].contains("Pin Channel"))
        host.click(at: try #require(host.point(of: "Mark as Read")))
        let catalog = try #require(app.servers.catalogs.first)
        for await isRead in Observations({ catalog.channels.first { $0.id == "weekly-digest" }?.inbox.isEmpty })
        where isRead == true { break }
        #expect(await FakeServer.read(through: 10, in: "weekly-digest", on: catalog.api.baseURL.absoluteString))
        host.update()
        let digest = try #require(host.screen.split(separator: "\n").first { $0.contains("Summarize the week") })
        #expect(!digest.contains("•"))
    }

    /// A folded server marks what its rows would: `?` while a channel waits on you, otherwise `•` while one other
    /// than the open channel holds a message for you. Archived channels mark neither.
    @Test func aFoldedServerMarksWhatItsChannelsOutsideArchivedHoldForYou() async throws {
        let quiet = try await live(ChannelCatalog(lead: FakeServer.lead, channels: [
            channel("Plans"), channel("Lisbon", group: .archived, waiting: true),
        ]))
        let id = try #require(quiet.servers.shown.first?.api.baseURL)
        let folded = try #require(ChannelList.sections(quiet.servers, open: nil, folded: [id]).first)
        #expect(folded.groups?.isEmpty == true)
        #expect(folded.mark == nil)

        let unread = try await live(ChannelCatalog(lead: FakeServer.lead, channels: [
            channel("Plans", unread: true), channel("Lisbon", group: .archived, waiting: true),
        ]))
        #expect(ChannelList.sections(unread.servers, open: nil).first?.mark == .unread)
        let plans = try #require(unread.servers.catalogs.first?.target("plans"))
        #expect(ChannelList.sections(unread.servers, open: plans).first?.mark == nil)

        let waiting = try await live(ChannelCatalog(lead: FakeServer.lead, channels: [
            channel("Plans", waiting: true), channel("Recipes", unread: true),
        ]))
        #expect(ChannelList.sections(waiting.servers, open: nil).first?.mark == .waiting)
    }

    /// A server's heading ends with `▾` while it's open and `▸` while it's folded, with `?` before it while a folded
    /// server's channel waits, and a click on it folds or opens it, as Enter does, which the status bar names.
    @Test func aServersHeadingMarksItsFoldAndAClickFoldsIt() async throws {
        let app = try await live(ChannelCatalog(lead: FakeServer.lead, channels: [channel("Plans", waiting: true)]))
        let host = TestHost(size: Size(columns: 140, rows: 30), reduceMotion: true) { app.body }
        func heading() throws -> (row: Int, text: Substring) {
            let rows = host.screen.split(separator: "\n", omittingEmptySubsequences: false)
            let row = try #require(rows.firstIndex { $0.contains("Studio") })
            return (row, rows[row])
        }
        #expect(try heading().text.hasSuffix("▾ │"))
        host.click(at: Point(column: 4, row: try heading().row))
        #expect(try heading().text.hasSuffix("? ▸ │"))
        #expect(!host.screen.contains("Plans"))
        #expect(host.statusBar.contains("⏎ show"))
        host.press(Key(.enter))
        #expect(try heading().text.hasSuffix("▾ │"))
        #expect(host.screen.contains("Plans"))
        #expect(host.statusBar.contains("⏎ hide"))
    }

    /// When the open channel is folded away, the cursor starts on the Archived row or the server's heading that holds
    /// it, so it always shows, and the status bar says what Enter does there.
    @Test func theCursorFindsTheOpenChannelFoldedAway() async throws {
        let app = try await live(ChannelCatalog(lead: FakeServer.lead,
                                                channels: [channel("Plans"), channel("Lisbon", group: .archived)]))
        let catalog = try #require(app.servers.catalogs.first)
        app.open(try #require(catalog.target("lisbon")))
        let host = TestHost(size: Size(columns: 140, rows: 30), reduceMotion: true) { app.body }
        app.focus.current = .channelList
        func line(_ text: String) -> Substring? { host.screen.split(separator: "\n").first { $0.contains(text) } }
        #expect(line("Archived 1")?.hasPrefix("▌") == true)
        #expect(host.statusBar.contains("⏎ show"))
        app.channelList.folded = [catalog.api.baseURL]
        #expect(line("Studio")?.hasPrefix("▌") == true)
        host.press(Key(.enter))
        #expect(line("Plans") != nil)
    }

    /// Who's working stacks up to three faces with how many more, and gives up faces, never the purpose's 10
    /// columns, as the list narrows. A blank row follows each channel.
    @Test func whoIsWorkingStacksAndGivesUpFacesAsTheListNarrows() async throws {
        let names = ["Ada", "Bo", "Cy", "Di", "Ed"]
        let app = try await live(ChannelCatalog(
            lead: FakeServer.lead, channels: [channel("Plans"), channel("Recipes")],
            members: names.map { ChannelAgent(id: $0.lowercased(), name: $0, channelId: "plans") },
            working: ["plans"] + names.map { $0.lowercased() }
        ))
        func plans(columns: Int) throws -> (rows: [Substring], index: Int) {
            let sections = ChannelList.sections(app.servers, open: nil)
            let theme = Theme(background: Color(hex: 0x282C34), foreground: Color(hex: 0xFFFFFF), colorScheme: nil,
                              depth: .truecolor)
            let lines = ChannelList.lines(of: sections, open: nil, cursor: nil, width: columns, theme: theme,
                                          now: .now, calendar: Studio.calendar)
            let host = TestHost(size: Size(columns: columns, rows: 12), reduceMotion: true) { List(lines) { $0 } }
            let rows = host.screen.split(separator: "\n", omittingEmptySubsequences: false)
            return (rows, try #require(rows.firstIndex { $0.contains("Plans") }))
        }
        let wide = try plans(columns: 40)
        // The lead works too, and leads the stack.
        #expect(wide.rows[wide.index + 1].contains("▐L▌A▌B▌ +3"))
        #expect(wide.rows[wide.index + 2].trimmingCharacters(in: .whitespaces).isEmpty)
        #expect(wide.rows[wide.index + 3].contains("Recipes"))
        let narrow = try plans(columns: 24)
        #expect(narrow.rows[narrow.index + 1].contains("▐L▌ +5"))
    }

    /// The list with the keyboard comes along as a drawer when the terminal narrows past where it docks, so the keys
    /// never go to a list you can't see.
    @Test func theListWithTheKeyboardBecomesADrawerAsTheTerminalNarrows() async throws {
        let app = try await Studio.app()
        let host = TestHost(size: Size(columns: 140, rows: 40), reduceMotion: true) { app.body }
        #expect(app.focus.current == .channelList)
        host.resize(to: Size(columns: 58, rows: 40))
        #expect(host.screen.contains("Toy Box"))
        #expect(app.drawer == .channelList)
        #expect(host.press(Key(.down)))
    }

    /// A click on `/ filter` starts a filter with the keyboard in its field, as `/` does.
    @Test func aClickOnFilterStartsOne() async throws {
        let app = try await Studio.app()
        let host = TestHost(size: Size(columns: 140, rows: 40), reduceMotion: true) { app.body }
        app.focus.current = .composer
        let heading = try #require(host.screen.split(separator: "\n").first { $0.contains("/ filter") })
        let column = heading.distance(from: heading.startIndex, to: heading.range(of: "/ filter")!.lowerBound)
        host.click(at: Point(column: column + 2, row: 1))
        #expect(app.focus.current == .channelListFilter)
        host.type("rec")
        #expect(host.screen.contains("Recipe box"))
        #expect(!host.screen.contains("Bug bash"))
    }

    /// The Inbox lists the channels with something for you, those waiting on you first, and leaves out archived
    /// channels, and the open channel unless it waits on you.
    @Test func theInboxLeavesArchivedChannelsAndTheOpenChannelsMessagesOut() async throws {
        let app = try await live(ChannelCatalog(lead: FakeServer.lead, channels: [
            channel("Recipes", unread: true), channel("Plans", waiting: true),
            channel("Lisbon", group: .archived, waiting: true),
        ]))
        let catalog = try #require(app.servers.catalogs.first)
        #expect(Inboxes.shown(app.servers, open: nil).map(\.target.channelID) == ["plans", "recipes"])
        #expect(Inboxes.shown(app.servers, open: catalog.target("recipes")).map(\.target.channelID) == ["plans"])
        #expect(Inboxes.shown(app.servers, open: catalog.target("plans")).map(\.target.channelID) == ["plans", "recipes"])
    }
}
