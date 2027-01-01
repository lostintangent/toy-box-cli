import Foundation
import Starling
import StarlingTesting
import Testing
import ToyBoxClient
import ToyBoxKit
@testable import Toy

/// A channel's inbox beside its row in the list, as design.md's A channel's inbox draws it: opened by resting the
/// pointer on a row or by Space, read and replied to there without opening the channel.
@Suite(.timeLimit(.minutes(1)))
struct ChannelInboxTests {
    /// The pointer resting half a second on any row opens its inbox beside the list, a quiet channel's being its reply
    /// alone. Crossing into it keeps it open, and leaving both closes it 0.3 s later, unless a click inside pinned it
    /// with the reply's keyboard. The open channel's row opens nothing.
    @Test func restingOnARowOpensItsInboxAndLeavingClosesIt() async throws {
        let app = try await Studio.app()
        let host = TestHost(size: Size(columns: 140, rows: 40), playing: .dark) { app.body }
        host.move(to: try #require(host.point(of: "Launch site")))
        host.advance(by: .seconds(1))
        #expect(app.channelList.inbox.open == nil)

        host.move(to: try #require(host.point(of: "Recipe box")))
        host.advance(by: .milliseconds(500))
        #expect(host.screen.contains("› Message the team"))

        let row = try #require(host.point(of: "Trip to Lisb"))
        host.move(to: row)
        host.advance(by: .milliseconds(400))
        #expect(!host.screen.contains("narrowed it to two windows"))
        host.advance(by: .milliseconds(100))
        let question = try #require(host.point(of: "narrowed it to two windows"))
        #expect(question.column > Panes(columns: 140, widths: app.widths).channelList)
        #expect(host.screen.contains("Lead has the details"))
        #expect(host.screen.contains("› Reply to Lead"))

        // Into the inbox, past the grace, it stays.
        host.move(to: question)
        host.advance(by: .seconds(1))
        #expect(host.screen.contains("narrowed it to two windows"))
        host.move(to: Point(column: 100, row: 38))
        host.advance(by: .milliseconds(200))
        #expect(host.screen.contains("narrowed it to two windows"))
        host.advance(by: .milliseconds(100))
        #expect(!host.screen.contains("narrowed it to two windows"))
        #expect(app.openChannel?.channelID == "launch-site")

        // A click inside pins it with the keyboard in the reply, so leaving keeps it, and a click outside closes it.
        host.move(to: row)
        host.advance(by: .milliseconds(500))
        host.click(at: try #require(host.point(of: "narrowed it to two windows")))
        #expect(app.focus.current == .inbox)
        host.move(to: Point(column: 100, row: 38))
        host.advance(by: .seconds(1))
        #expect(host.screen.contains("narrowed it to two windows"))
        host.click(at: Point(column: 100, row: 38))
        #expect(!host.screen.contains("narrowed it to two windows"))
        #expect(app.focus.current != .inbox)
    }

    /// Space on the row under the list's cursor opens its inbox with the reply's keyboard and its keys in the status
    /// bar, and a number answers the one open request, which closes it once the reply is on its way, back on the list,
    /// with the row wearing the check for 2 seconds.
    @Test func spaceOpensItAndANumberAnswersWithTheRowsCheck() async throws {
        let app = try await Studio.app()
        let host = TestHost(size: Size(columns: 140, rows: 40), playing: .light) { app.body }
        app.focus.current = .channelList
        #expect(host.statusBar.contains("␣ inbox"))
        host.press(Key(" "))
        #expect(app.focus.current == .inbox)
        #expect(host.statusBar.contains("1–3 answer   ↑ messages   ⏎ open   ⎋ close"))

        let store = try #require(app.servers.catalogs.first?.channel(id: "trip-to-lisbon"))
        let inbox = app.channelList.inbox
        host.press(Key("2"))
        for await sent in Observations({ store.sending.map(\.text) }) where sent == ["May 15–18"] { break }
        for await open in Observations({ inbox.open }) where open == nil { break }
        host.update()
        #expect(!host.screen.contains("narrowed it to two windows"))
        #expect(app.focus.current == .channelList)
        #expect(app.openChannel?.channelID == "launch-site")
        let lisbon = try #require(host.screen.split(separator: "\n").first { $0.contains("Plan four days") })
        #expect(lisbon.contains("✓"))
        await host.wait(for: .seconds(3))
        let settled = try #require(host.screen.split(separator: "\n").first { $0.contains("Plan four days") })
        #expect(!settled.contains("✓"))
    }

    /// The reply is the channel's own draft, so what you type there is in its composer too and closing keeps it, and
    /// Enter sends it.
    @Test func theReplyIsTheChannelsDraftAndEnterSendsIt() async throws {
        let app = try await Studio.app()
        let host = TestHost(size: Size(columns: 96, rows: 34), playing: .dark) { app.body }
        host.press(Key("b", .control))
        host.press(.down)
        host.press(.down)
        host.press(Key(" "))
        #expect(host.screen.contains("› Message the team"))
        host.type("Send it Friday")
        #expect(host.statusBar.contains("⏎ send   ⇧⏎ new line   ⎋ close"))
        try expectSnapshot(host.svg(), named: "inbox-96-dark-replying")
        host.press(.escape)
        #expect(app.channelList.inbox.open == nil)

        app.open(try #require(app.servers.catalogs.first?.target("weekly-digest")))
        #expect(app.composer?.draft.text == "Send it Friday")
        app.open(try #require(app.servers.catalogs.first?.target("launch-site")))
        app.channelList.inbox.pin(try #require(app.servers.catalogs.first?.target("weekly-digest")), app: app)
        host.update()
        #expect(host.screen.contains("Send it Friday"))
        let store = try #require(app.servers.catalogs.first?.channel(id: "weekly-digest"))
        host.press(.enter)
        for await sent in Observations({ store.sending.map(\.text) }) where sent == ["Send it Friday"] { break }
    }

    /// A click on a message reads it and every one before it, and what it read fades into the panel. Reading the last
    /// with the reply empty closes the inbox as the fade ends.
    @Test func aClickReadsThroughAMessageAndItFades() async throws {
        let app = try await Studio.app()
        let host = TestHost(size: Size(columns: 140, rows: 40), playing: .dark, reduceMotion: false) { app.body }
        app.channelList.inbox.pin(try #require(app.servers.catalogs.first?.target("weekly-digest")), app: app)
        host.update()
        host.click(at: try #require(host.point(of: "I tightened the intro")))
        let address = try #require(app.servers.catalogs.first?.api.baseURL.absoluteString)
        #expect(await FakeServer.read(through: 10, in: "weekly-digest", on: address))
        host.update()
        #expect(host.screen.contains("I tightened the intro"))
        await host.wait(for: .milliseconds(100))
        try expectSnapshot(host.svg(), named: "inbox-140-dark-reading")
        #expect(app.channelList.inbox.open != nil)
        await host.wait(for: .milliseconds(100))
        #expect(!host.screen.contains("I tightened the intro"))
        #expect(!host.screen.contains("You’re caught up"))
        #expect(app.channelList.inbox.open == nil)
    }

    /// An inbox emptied other than by reading it with the reply empty, as by a read on another device, says you're
    /// caught up in the middle of the rows its messages held, so the reply stays put, until you leave it.
    @Test func anInboxEmptiedElsewhereSaysYoureCaughtUpUntilYouLeave() async throws {
        let app = try await Studio.app()
        let host = TestHost(size: Size(columns: 140, rows: 40), playing: .dark) { app.body }
        let digest = try #require(app.servers.catalogs.first?.target("weekly-digest"))
        app.channelList.inbox.pin(digest, app: app)
        host.update()
        let reply = try #require(host.point(of: "› Message the team"))
        var catalog = Studio.studio
        let index = try #require(catalog.channels.firstIndex { $0.id == "weekly-digest" })
        catalog.channels[index].inbox = []
        catalog.channels[index].seenThrough = 10
        FakeServer.update(catalog, on: digest.serverURL)
        let catalogs = app.servers.catalogs
        for await isEmpty in Observations({ catalogs.first?.channels.first { $0.id == "weekly-digest" }?.inbox.isEmpty })
        where isEmpty == true { break }
        await host.wait(for: .seconds(5))
        let line = try #require(host.point(of: "✓ You’re caught up"))
        #expect(host.point(of: "› Message the team") == reply)
        // A blank row under the top border, then the rows the messages held, then a blank row over the reply.
        let rows = host.screen.split(separator: "\n", omittingEmptySubsequences: false)
        let top = try #require(rows.indices.last { $0 < line.row && rows[$0].contains("╭") })
        let (above, below) = (line.row - (top + 2), reply.row - 2 - line.row)
        #expect(above + below >= 2 && (above == below || above == below - 1))
        #expect(app.channelList.inbox.open == digest)
        host.press(.escape)
        #expect(app.channelList.inbox.open == nil)
    }

    /// ↑ from the empty reply moves among the messages from the newest, where Enter reads through the one you're on,
    /// though a request stays until it's answered, and ↓ past the newest goes back to the reply.
    @Test func upMovesAmongTheMessagesWhereEnterReads() async throws {
        let app = try await Studio.app()
        let host = TestHost(size: Size(columns: 140, rows: 40), playing: .dark) { app.body }
        app.focus.current = .channelList
        host.press(Key(" "))
        host.press(.up)
        #expect(app.focus.current == .inboxMessages)
        #expect(host.statusBar.contains("↑↓ move   o open   ⎋ reply"))
        host.press(.enter)
        #expect(host.screen.contains("narrowed it to two windows"))
        host.press(.up)
        #expect(host.statusBar.contains("↑↓ move   ⏎ read   o open   ⎋ reply"))
        try expectSnapshot(host.svg(), named: "inbox-140-dark-moving")
        host.press(.down)
        host.press(.down)
        #expect(app.focus.current == .inbox)
        host.press(.up)
        host.press(.up)
        host.press(.enter)
        let address = try #require(app.servers.catalogs.first?.api.baseURL.absoluteString)
        #expect(await FakeServer.read(through: 9, in: "trip-to-lisbon", on: address))
        host.update()
        #expect(!host.screen.contains("Lead has the details"))
        #expect(host.screen.contains("narrowed it to two windows"))
        #expect(app.focus.current == .inbox)
    }

    /// While several requests are open, one reply answers them all, so each quick reply ends in `+`, the numbers run
    /// on across the requests, and a number adds its reply to the draft rather than sending it.
    @Test func withSeveralRequestsOpenAChoiceJoinsTheReply() async throws {
        let app = try await Studio.app()
        var studio = Studio.studio
        let lisbon = try #require(studio.channels.firstIndex { $0.id == "trip-to-lisbon" })
        studio.channels[lisbon].inbox = [
            Studio.message(9, "2026-12-08T19:12:00Z", .agent("trip-to-lisbon"), .text("Should the apartment have a washer?"),
                           request: true, replies: ["Yes", "Doesn't matter"]),
            Studio.message(10, "2026-12-08T19:18:00Z", .agent("trip-to-lisbon"),
                           .text("Which window should I book: **May 8–11** or **May 15–18**?"),
                           request: true, replies: ["May 8–11", "May 15–18"]),
        ]
        let address = try #require(app.servers.catalogs.first?.api.baseURL.absoluteString)
        FakeServer.update(studio, on: address)
        let catalogs = app.servers.catalogs
        for await count in Observations({ catalogs.first?.channels.first { $0.id == "trip-to-lisbon" }?.requests.count })
        where count == 2 { break }
        let host = TestHost(size: Size(columns: 140, rows: 40), playing: .light) { app.body }
        app.focus.current = .channelList
        host.press(Key(" "))
        #expect(host.screen.contains("1 Yes +"))
        #expect(host.screen.contains("4 May 15–18 +"))
        #expect(host.statusBar.contains("1–4 add"))
        host.press(Key("4"))
        let catalog = try #require(catalogs.first)
        let target = try #require(catalog.target("trip-to-lisbon"))
        let inbox = try #require(app.channelList.inbox.inbox(target, app: app))
        #expect(app.channelList.inbox.cards.composer(for: inbox).draft.text == "May 15–18")
        #expect(app.channelList.inbox.open != nil)
        host.type(", and a washer")
        try expectSnapshot(host.svg(), named: "inbox-140-light-several")
    }

    /// Where the room under the row is short of the whole inbox, its messages give up rows and scroll, so the reply
    /// still shows, opening with the request's quick replies just above it. Shorter still, it rises over its row, just
    /// far enough to stay whole above the status bar. Moving up among the messages scrolls back to Kit's.
    @Test(arguments: [28, 24])
    func whereRoomIsShortTheMessagesScrollAndTheReplyShows(rows: Int) async throws {
        let app = try await Studio.app()
        let host = TestHost(size: Size(columns: 58, rows: rows), playing: .light) { app.body }
        host.press(Key("b", .control))
        host.advance(by: .milliseconds(200))
        host.press(Key(" "))
        #expect(host.screen.contains("› Reply to Lead"))
        let lines = host.screen.split(separator: "\n", omittingEmptySubsequences: false)
        #expect(lines.firstIndex { $0.contains("╰──") } == rows - 2)
        let answers = try #require(host.point(of: "1 May 8–11"))
        let reply = try #require(host.point(of: "› Reply to Lead"))
        #expect(reply.row - answers.row <= 4)
        #expect(!host.screen.contains("Lead has the details"))
        host.press(.up)
        host.press(.up)
        #expect(host.screen.contains("Lead has the details"))
    }

    /// Messages past 24 rows scroll with the wheel, with `↓` in the right border while there's more below and `↑`
    /// while there's more above. They open with the request's quick replies in view, just above the reply.
    @Test func aLongInboxScrollsWithItsMarks() async throws {
        let app = try await Studio.app()
        var catalog = Studio.studio
        let lisbon = try #require(catalog.channels.firstIndex { $0.id == "trip-to-lisbon" })
        let days = (1...24).map { "- Day \($0) in Lisbon" }.joined(separator: "\n")
        catalog.channels[lisbon].inbox = [Studio.message(10, "2026-12-08T19:18:00Z", .agent("trip-to-lisbon"),
                                                         .text(days), request: true, replies: ["Book it", "Not yet"])]
        let address = try #require(app.servers.catalogs.first?.api.baseURL.absoluteString)
        FakeServer.update(catalog, on: address)
        let catalogs = app.servers.catalogs
        for await words in Observations({ catalogs.first?.channels.first { $0.id == "trip-to-lisbon" }?.inbox.first?.text })
        where words == days { break }
        let host = TestHost(size: Size(columns: 140, rows: 40), playing: .dark) { app.body }
        app.focus.current = .channelList
        host.press(Key(" "))
        func border(of text: String) throws -> Character {
            let point = try #require(host.point(of: text))
            let row = host.screen.split(separator: "\n", omittingEmptySubsequences: false)[point.row]
            return try #require(row.dropFirst(point.column).first { $0 == "│" || $0 == "↑" || $0 == "↓" })
        }
        #expect(host.screen.contains("1 Book it"))
        #expect(!host.screen.contains("Day 1 in"))
        #expect(try border(of: "Day 24 in") == "│")
        // The messages' first row, a blank row under the top border, has more above it.
        let lines = host.screen.split(separator: "\n", omittingEmptySubsequences: false)
        let top = try #require(lines.firstIndex { $0.contains("╭") })
        let day = try #require(host.point(of: "Day 24 in"))
        #expect(lines[top + 2].dropFirst(day.column).contains("↑"))
        for _ in 0..<10 { host.scroll(.up, at: day) }
        #expect(try border(of: "Day 1 in") == "│")
        #expect(!host.screen.contains("1 Book it"))
        #expect(host.screen.split(separator: "\n", omittingEmptySubsequences: false)
            .contains { $0.dropFirst(day.column).contains("↓") })
    }

    /// A click on one of a message's pictures opens the channel with that picture in the viewer over it, and a click
    /// on a message's time opens the channel at the message.
    @Test func aPictureOrATimeOpensTheChannel() async throws {
        let app = try await Studio.app()
        let host = TestHost(size: Size(columns: 140, rows: 40), playing: .dark) { app.body }
        app.focus.current = .channelList
        host.press(Key(" "))
        // The second picture, under the words and 22 columns in.
        let words = try #require(host.point(of: "I book?"))
        host.click(at: Point(column: words.column + 25, row: words.row + 3))
        #expect(app.openChannel?.channelID == "trip-to-lisbon")
        #expect(app.viewer.shown?.index == 1)
        #expect(app.channelList.inbox.open == nil)

        app.viewer.close(app: app)
        app.open(try #require(app.servers.catalogs.first?.target("launch-site")))
        app.channelList.inbox.pin(try #require(app.servers.catalogs.first?.target("weekly-digest")), app: app)
        host.update()
        let kit = try #require(host.point(of: "Kit"))
        let time = try #require(host.points(of: "Friday").first { $0.row == kit.row })
        host.click(at: time)
        #expect(app.openChannel?.channelID == "weekly-digest")
        #expect(app.focus.current == .transcript)
    }

    nonisolated static let sizes = [Size(columns: 200, rows: 52), Size(columns: 140, rows: 40), Size(columns: 96, rows: 34),
                        Size(columns: 58, rows: 34)]

    /// Trip to Lisbon's inbox, opened by Space, beside the list where there are 40 columns beside it and under the row
    /// where there aren't, as at 58, where the list is a drawer.
    @Test(arguments: sizes, [ColorScheme.dark, .light])
    func besideTheListOrUnderTheRow(size: Size, colorScheme: ColorScheme) async throws {
        let app = try await Studio.app()
        let host = TestHost(size: size, playing: colorScheme) { app.body }
        if Panes(columns: size.columns, widths: app.widths).isChannelListDocked {
            app.focus.current = .channelList
        } else {
            host.press(Key("b", .control))
            host.advance(by: .milliseconds(200))
        }
        host.press(Key(" "))
        // Where the messages don't all fit, the request's quick replies show just above the reply.
        let message = try #require(host.point(of: "1 May 8–11"))
        let row = try #require(host.point(of: "Plan four days"))
        if size.columns < 60 { #expect(message.row > row.row) } else { #expect(message.column > row.column + 20) }
        try expectSnapshot(host.svg(), named: "inbox-\(size.columns)-\(colorScheme)")
    }
}
