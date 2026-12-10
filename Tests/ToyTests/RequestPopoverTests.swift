import Foundation
import Starling
import StarlingTesting
import Testing
import ToyBoxKit
@testable import Toy

/// A waiting channel's request beside the list, as design.md's Answering from the list draws it: opened by resting the
/// pointer on its row or by Space, and answered there without opening the channel.
@Suite(.timeLimit(.minutes(1)))
struct RequestPopoverTests {
    /// The pointer resting half a second on a waiting row opens its request beside the list. Crossing into it keeps it
    /// open, and leaving both closes it 0.3 s later, unless a click inside pinned it. The open channel's row opens
    /// nothing.
    @Test func restingOnAWaitingRowOpensItsRequestAndLeavingClosesIt() async throws {
        let app = try await Studio.app()
        let host = TestHost(size: Size(columns: 140, rows: 40), playing: .dark) { app.body }
        // The open channel's request is in its transcript, so its row opens nothing.
        host.move(to: try #require(host.point(of: "Launch site")))
        host.advance(by: .seconds(1))
        #expect(app.channelList.requests.open == nil)

        let row = try #require(host.point(of: "Trip to Lisb"))
        host.move(to: row)
        host.advance(by: .milliseconds(400))
        #expect(!host.screen.contains("narrowed it to two windows"))
        host.advance(by: .milliseconds(100))
        let question = try #require(host.point(of: "narrowed it to two windows"))
        #expect(question.column > Panes(columns: 140, widths: app.widths).channelList)

        // Into the popover, past the grace, it stays.
        host.move(to: question)
        host.advance(by: .seconds(1))
        #expect(host.screen.contains("narrowed it to two windows"))
        host.move(to: Point(column: 100, row: 35))
        host.advance(by: .milliseconds(200))
        #expect(host.screen.contains("narrowed it to two windows"))
        host.advance(by: .milliseconds(100))
        #expect(!host.screen.contains("narrowed it to two windows"))
        #expect(app.openChannel?.channelID == "launch-site")

        // A click inside pins it with the keyboard, so leaving keeps it, and a click outside closes it.
        host.move(to: row)
        host.advance(by: .milliseconds(500))
        host.click(at: try #require(host.point(of: "narrowed it to two windows")))
        #expect(app.focus.current == .request)
        host.move(to: Point(column: 100, row: 35))
        host.advance(by: .seconds(1))
        #expect(host.screen.contains("narrowed it to two windows"))
        host.click(at: Point(column: 100, row: 35))
        #expect(!host.screen.contains("narrowed it to two windows"))
        #expect(app.focus.current != .request)
    }

    /// Space on the waiting row under the list's cursor opens its request pinned, with the keyboard and its keys in the
    /// status bar, and a number answers it, which closes it once the reply is on its way, back on the list.
    @Test func spaceOpensItPinnedAndANumberAnswersIt() async throws {
        let app = try await Studio.app()
        let host = TestHost(size: Size(columns: 140, rows: 40), playing: .light) { app.body }
        app.focus.current = .channelList
        #expect(host.statusBar.contains("␣ answer"))
        host.press(Key(" "))
        #expect(app.focus.current == .request)
        #expect(host.statusBar.contains("1–3 answer   r reply   ⏎ open   ⎋ close"))
        try expectSnapshot(host.svg(), named: "request-140-light")

        let store = try #require(app.servers.catalogs.first?.channel(id: "trip-to-lisbon"))
        let cards = app.channelList.requests.cards
        host.press(Key("2"))
        for await sent in Observations({ store.sending.map(\.text) }) where sent == ["May 15–18"] { break }
        for await answering in Observations({ cards.replying != nil }) where !answering { break }
        host.update()
        #expect(!host.screen.contains("narrowed it to two windows"))
        #expect(app.focus.current == .channelList)
        #expect(app.openChannel?.channelID == "launch-site")
    }

    /// `r` turns the chips into a field that goes to the requester, Esc goes back to the chips and then closes the
    /// popover, and Enter sends what's typed.
    @Test func replyTurnsTheChipsIntoAFieldThatSends() async throws {
        let app = try await Studio.app()
        let host = TestHost(size: Size(columns: 96, rows: 34), playing: .dark) { app.body }
        host.press(Key("b", .control))
        host.press(Key(" "))
        host.press(Key("r"))
        #expect(host.screen.contains("› Reply to"))
        #expect(host.statusBar.contains("⏎ send   ⎋ back"))
        host.press(.escape)
        #expect(host.screen.contains("r Reply"))
        host.press(Key("r"))
        host.type("Book the quiet week")
        try expectSnapshot(host.svg(), named: "request-96-dark-replying")

        let store = try #require(app.servers.catalogs.first?.channel(id: "trip-to-lisbon"))
        let cards = app.channelList.requests.cards
        host.press(.enter)
        for await sent in Observations({ store.sending.map(\.text) })
        where sent.first?.hasSuffix("Book the quiet week") == true { break }
        for await answering in Observations({ cards.replying != nil }) where !answering { break }
        host.update()
        #expect(!host.screen.contains("narrowed it to two windows"))
    }

    /// A request answered elsewhere while you're typing a reply to it holds until you're done, and going back from
    /// the reply then closes it and gives the keyboard back to the list, since the request has gone.
    @Test func aRequestAnsweredElsewhereClosesOnceYourReplyEnds() async throws {
        let app = try await Studio.app()
        let host = TestHost(size: Size(columns: 140, rows: 40), playing: .dark) { app.body }
        app.focus.current = .channelList
        host.press(Key(" "))
        host.press(Key("r"))
        #expect(host.screen.contains("› Reply to"))

        var catalog = Studio.studio
        let lisbon = try #require(catalog.channels.firstIndex { $0.id == "trip-to-lisbon" })
        catalog.channels[lisbon].requestSequence = nil
        catalog.channels[lisbon].request = nil
        let address = try #require(app.servers.catalogs.first?.api.baseURL.absoluteString)
        FakeServer.update(catalog, on: address)
        let catalogs = app.servers.catalogs
        for await waits in Observations({ catalogs.first?.channels.first { $0.id == "trip-to-lisbon" }?.requestSequence != nil })
        where !waits { break }
        #expect(host.screen.contains("› Reply to"))

        host.press(.escape)
        #expect(app.channelList.requests.open == nil)
        #expect(app.focus.current == .channelList)
    }

    /// Where the room under the row is short of the whole request, its words give up rows and scroll, so its
    /// pictures and its answers still show. Shorter still, it rises over its row, just far enough to stay whole above
    /// the status bar.
    @Test(arguments: [28, 24])
    func whereRoomIsShortTheWordsScrollAndTheAnswersShow(rows: Int) async throws {
        let app = try await Studio.app()
        let host = TestHost(size: Size(columns: 58, rows: rows), playing: .light) { app.body }
        host.press(Key("b", .control))
        host.advance(by: .milliseconds(200))
        host.press(Key(" "))
        #expect(host.screen.contains("1 May 8–11"))
        #expect(host.screen.contains("r Reply"))
        let lines = host.screen.split(separator: "\n", omittingEmptySubsequences: false)
        #expect(lines.firstIndex { $0.contains("╰──") } == rows - 2)
        #expect(!host.screen.contains("Which should I book?"))
        for _ in 0..<5 { host.press(.down) }
        #expect(host.screen.contains("Which should I book?"))
    }

    /// A request past 15 lines scrolls with ↑ and ↓ while the popover has the keyboard, with `↓` in its right border
    /// while there's more below and `↑` while there's more above.
    @Test func aLongRequestScrollsWithItsMarks() async throws {
        let app = try await Studio.app()
        var catalog = Studio.studio
        let lisbon = try #require(catalog.channels.firstIndex { $0.id == "trip-to-lisbon" })
        let days = (1...20).map { "- Day \($0) in Lisbon" }.joined(separator: "\n")
        catalog.channels[lisbon].request = ChannelMessage(id: "message-9", sequence: 9, timestamp: "2026-12-08T19:18:00Z",
                                                          sender: .agent("trip-to-lisbon"), content: .text(days),
                                                          request: true, replies: ["Book it"])
        let address = try #require(app.servers.catalogs.first?.api.baseURL.absoluteString)
        FakeServer.update(catalog, on: address)
        let catalogs = app.servers.catalogs
        for await words in Observations({ catalogs.first?.channels.first { $0.id == "trip-to-lisbon" }?.request?.text })
        where words == days { break }
        let host = TestHost(size: Size(columns: 140, rows: 40), playing: .dark) { app.body }
        app.focus.current = .channelList
        host.press(Key(" "))
        func border(of text: String) throws -> Character {
            let point = try #require(host.point(of: text))
            let row = host.screen.split(separator: "\n", omittingEmptySubsequences: false)[point.row]
            return try #require(row.dropFirst(point.column).first { $0 == "│" || $0 == "↑" || $0 == "↓" })
        }
        #expect(try border(of: "Day 1 in") == "│")
        #expect(try border(of: "Day 15 in") == "↓")
        #expect(!host.screen.contains("Day 16 in"))
        for _ in 0..<5 { host.press(.down) }
        #expect(!host.screen.contains("Day 5 in"))
        #expect(try border(of: "Day 6 in") == "↑")
        #expect(try border(of: "Day 20 in") == "│")
        host.press(.down)
        #expect(host.screen.contains("Day 6 in"))
    }

    /// A click on one of the request's pictures, which sit two abreast under its words, opens the channel with that
    /// picture in the viewer over it, as the Mac's popover does.
    @Test func aPictureOpensTheChannelWithItInTheViewer() async throws {
        let app = try await Studio.app()
        let host = TestHost(size: Size(columns: 140, rows: 40), playing: .dark) { app.body }
        app.focus.current = .channelList
        host.press(Key(" "))
        // The second picture, a blank row under the words and 24 columns in.
        let words = try #require(host.point(of: "apartment is free"))
        host.click(at: Point(column: words.column + 27, row: words.row + 3))
        #expect(app.openChannel?.channelID == "trip-to-lisbon")
        #expect(app.viewer.shown?.index == 1)
        #expect(app.channelList.requests.open == nil)
    }

    /// Opened by the pointer at 200 in dark, and at 58, where the drawer leaves no room beside it, under the row with
    /// a choice made.
    @Test func besideTheListAndUnderTheRow() async throws {
        let app = try await Studio.app()
        let wide = TestHost(size: Size(columns: 200, rows: 52), playing: .dark) { app.body }
        wide.move(to: try #require(wide.point(of: "Trip to Lisbon")))
        wide.advance(by: .milliseconds(500))
        try expectSnapshot(wide.svg(), named: "request-200-dark")

        let narrow = try await Studio.app()
        let host = TestHost(size: Size(columns: 58, rows: 34), playing: .light) { narrow.body }
        host.press(Key("b", .control))
        host.advance(by: .milliseconds(200))
        host.press(Key(" "))
        let question = try #require(host.point(of: "I've narrowed"))
        let row = try #require(host.point(of: "Trip to Lisbon"))
        #expect(question.row > row.row + 1)
        host.press(Key("1"))
        try expectSnapshot(host.svg(), named: "request-58-light-chosen")
    }
}
