import Foundation
import Starling
import StarlingTesting
import Testing
import ToyBoxClient
import ToyBoxKit
@testable import Toy

@Suite(.timeLimit(.minutes(1)))
struct ComposerTests {
    /// From the list, Esc gives the composer the keyboard. Its bottom edge says who a draft goes to, a mention
    /// completes from the menu with Tab, and Enter sends the draft through the outbox and clears it.
    @Test func aDraftSaysWhoItReachesAndSends() async throws {
        let app = try await Studio.app()
        let composer = try #require(app.composer)
        let host = TestHost(size: Size(columns: 140, rows: 40), playing: .dark) {
            app.body
        }
        host.press(.escape)
        #expect(app.focus.current == .composer)
        #expect(host.screen.contains("To Lead"))
        #expect(host.screen.contains("? Input needed"))
        host.type("Looks great @i")
        #expect(host.screen.contains("Iris"))
        try expectSnapshot(host.svg(), named: "composer-mention-140")
        host.press(.tab)
        #expect(composer.draft.text == "Looks great @iris ")
        #expect(host.screen.contains("To Iris"))
        let store = composer.store
        composer.draft.text = "Ship it with @nobody"
        host.update()
        #expect(host.screen.contains("! No one will be notified"))
        composer.draft.text = "Ship it."
        host.press(.enter)
        for await sent in Observations({ store.sending.map(\.text) }) where sent == ["Ship it."] { break }
        for await cleared in Observations({ composer.draft.text.isEmpty }) where cleared { break }
    }

    /// In a composer narrower than the mention menu wants, the menu keeps to the composer's width and cuts the
    /// choices' words short.
    @Test func theMentionMenuFitsANarrowComposer() async throws {
        let app = try await Studio.app()
        let host = TestHost(size: Size(columns: 46, rows: 34), playing: .dark) { app.body }
        app.focus.current = .composer
        host.type("@")
        #expect(host.screen.contains("Iris"))
        // A border that wrapped would leave a corner on a row of its own.
        for row in host.screen.split(separator: "\n") {
            #expect(row.filter { $0 == "╭" }.count == row.filter { $0 == "╮" }.count)
        }
    }

    /// Until the channel loads, the composer doesn't know who a draft reaches, so its edge says nothing rather than
    /// that no one will be notified.
    @Test func aLoadingChannelsComposerSaysNothingOfItsAudience() async throws {
        let app = try ToyApp.scratch(FakeServer.host(FakeServer.server(named: "mac-studio"), catalog: Studio.studio),
                                     now: Studio.now)
        let servers = app.servers
        for await isLive in Observations({ servers.shown.first?.connection == .connected }) where isLive { break }
        app.open(try #require(servers.catalogs.first?.target("launch-site")))
        let host = TestHost(size: Size(columns: 140, rows: 40), playing: .dark) { app.body }
        #expect(host.screen.contains("Message #launch-site"))
        #expect(!host.screen.contains("No one will be notified"))
    }

    /// With nothing written, a digit answers the waiting request with that quick reply. A click on a quick reply sends
    /// it even with a draft, which it leaves alone along with the keyboard.
    @Test(arguments: [false, true])
    func aDigitOrAClickOnAQuickReplySendsIt(byClick: Bool) async throws {
        let app = try await Studio.app()
        let composer = try #require(app.composer)
        let host = TestHost(size: Size(columns: 140, rows: 40), playing: .dark) { app.body }
        app.focus.current = .composer
        if byClick {
            composer.draft.text = "Not yet"
            let chip = try #require(host.points(of: "2 Ship B").last)
            host.click(at: Point(column: chip.column + 2, row: chip.row))
        } else {
            composer.draft.text = ""
            host.press(Key("2"))
        }
        let store = composer.store
        for await sent in Observations({ store.sending.map(\.text) }) where sent == ["Ship B"] { break }
        #expect(composer.draft.text == (byClick ? "Not yet" : ""))
        #expect(app.focus.current == .composer)
    }

    /// Answering a request plays its motion: the chip you chose takes the selection's fill, and once your reply is on
    /// its way the request's tag gives way to `✓ Replied` as its wash fades, and its quick replies close up as the
    /// fade ends, 300 ms later. Under reduced motion it's answered at once. The server refuses the first reply, so the test
    /// waits for the reply the stream brings too.
    @Test(arguments: [false, true])
    func answeringARequestFadesIt(reduceMotion: Bool) async throws {
        let app = try await Studio.app()
        let transcript = try #require(app.transcript)
        let host = TestHost(size: Size(columns: 140, rows: 40), reduceMotion: reduceMotion,
                            wallClock: Studio.now) { app.body }
        app.focus.current = .composer
        host.press(Key("2"))
        #expect(transcript.answering?.reply == 1)
        let address = transcript.store.api.baseURL.absoluteString
        FakeServer.send(ChannelMessage(id: "message-10", sequence: 10, timestamp: "2026-12-08T19:45:00Z", sender: .user,
                                       content: .text("Ship B")),
                        revision: 10, in: "launch-site", on: address)
        for await _ in Observations({ transcript.version })
        where transcript.answering?.replied != nil && transcript.store.messages.last?.sequence == 10 { break }
        host.update()
        if reduceMotion {
            #expect(host.screen.contains("✓ Replied"))
            #expect(!host.screen.contains("Press 1–3"))
            return
        }
        #expect(host.screen.contains("? Needs your reply"))
        #expect(host.screen.contains("Press 1–3"))
        host.advance(by: .milliseconds(200))
        #expect(host.screen.contains("✓ Replied"))
        #expect(host.screen.contains("Press 1–3"))
        host.advance(by: .milliseconds(200))
        #expect(host.screen.contains("✓ Replied"))
        #expect(!host.screen.contains("Press 1–3"))
    }

    /// Typing writes a draft at most once a second, so ⌃C, which quits, and ⌃Z, which suspends, write what was just
    /// typed first.
    @Test(arguments: [Key("c", .control), Key("z", .control)])
    func quittingOrSuspendingWritesWhatWasJustTyped(key: Key) async throws {
        let folder = URL.temporaryDirectory.appending(path: "ToyTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        let app = try await Studio.app(folder: folder)
        let host = TestHost(size: Size(columns: 140, rows: 40), reduceMotion: true) { app.body }
        app.focus.current = .composer
        host.type("Ship it tonight")
        host.press(key)
        let drafts = folder.appending(path: "Drafts", directoryHint: .isDirectory)
        let saved = try FileManager.default.contentsOfDirectory(at: drafts, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "json" }.map { try String(contentsOf: $0, encoding: .utf8) }
        #expect(saved.contains { $0.contains("Ship it tonight") })
    }

    /// Keys that arrive together, as a fast typist's last word and Enter do, send the whole draft, and a digit inside
    /// it is part of the sentence rather than a quick reply.
    @Test func enterRightAfterTypingSendsEveryWord() async throws {
        let app = try await Studio.app()
        let composer = try #require(app.composer)
        let host = TestHost(size: Size(columns: 140, rows: 40), playing: .dark) {
            app.body
        }
        host.press(.escape)
        composer.draft.text = ""
        host.type("Take 2 of the hero")
        host.press(.enter)
        let store = composer.store
        for await sent in Observations({ store.sending.map(\.text) }) where !sent.isEmpty {
            #expect(sent == ["Take 2 of the hero"])
            break
        }
    }

    /// Words selected in a field keep their ink on the selection's fill, as the row you're on does, and go to reverse
    /// video where there are no fills.
    @Test(arguments: [ColorDepth.truecolor, .ansi])
    func aSelectionSitsOnTheSelectionsFill(depth: ColorDepth) async throws {
        let app = try await Studio.app()
        let host = TestHost(size: Size(columns: 140, rows: 40), playing: .dark,
                            capabilities: Capabilities(colorDepth: depth)) { app.body }
        host.press(.escape)
        try #require(app.composer).draft.text = ""
        host.type("Ship the hero today")
        host.press(Key(.left, [.alt, .shift]))
        let theme = Theme(background: Color(hex: 0x282C34), foreground: Color(hex: 0xFFFFFF), colorScheme: .dark,
                          depth: depth)
        let selected = host.terminal.style(at: try #require(host.point(of: "today")))
        let unselected = host.terminal.style(at: try #require(host.point(of: "hero")))
        if depth == .truecolor {
            #expect(selected.background == theme.selection)
            #expect(unselected.background != theme.selection)
        } else {
            #expect(selected.attributes.contains(.inverse))
            #expect(!unselected.attributes.contains(.inverse))
        }
    }

    /// `/attach` anywhere in a draft takes paths as a terminal types dropped files', with their spaces escaped or
    /// quoted, attaches the pictures there as chips over the draft and leaves the words. A pasted path, as a dropped
    /// file arrives, attaches too. Backspace at the draft's start takes off the last chip, and a click any.
    @Test func attachOrADroppedFileAddsPicturesThatBackspaceAndAClickTakeOff() async throws {
        let app = try await Studio.app()
        let composer = try #require(app.composer)
        let folder = URL.temporaryDirectory.appending(path: "Screen Shots \(UUID())")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let hero = folder.appending(path: "Hero shot.png"), pricing = folder.appending(path: "pricing-table.png")
        try #require(Data(base64Encoded: Studio.picture(of: [.a]))).write(to: hero)
        try #require(Data(base64Encoded: Studio.picture(of: [.a, .b]))).write(to: pricing)
        let host = TestHost(size: Size(columns: 140, rows: 40), playing: .dark) {
            app.body
        }
        host.press(.escape)
        composer.draft.text = ""
        host.type("Here's the hero /attach \(hero.path.replacing(" ", with: "\\ "))")
        host.press(.enter)
        let draft = composer.draft
        for await names in Observations({ draft.attachments.map(\.name) }) where names == ["Hero shot.png"] { break }
        #expect(draft.text == "Here's the hero")
        host.paste("'\(pricing.path)'")
        for await names in Observations({ draft.attachments.map(\.name) })
        where names == ["Hero shot.png", "pricing-table.png"] { break }
        #expect(draft.text == "Here's the hero")
        draft.text = ""
        host.update()
        try expectSnapshot(host.svg(), named: "composer-attachments-140")
        host.press(.backspace)
        #expect(draft.attachments.map(\.name) == ["Hero shot.png"])
        host.click(at: try #require(host.point(of: "Hero shot.png")))
        #expect(draft.attachments.isEmpty)
    }

    /// At 80 by 24 the status bar names the open channel with the Inbox's bare mark at its far end,
    /// the tray leaves the composer's top edge, and the field grows to 3 lines at most.
    @Test func underTwentyFiveRowsTheTrayLeaves() async throws {
        let app = try await Studio.busyApp()
        let composer = try #require(app.composer)
        let host = TestHost(size: Size(columns: 80, rows: 24), playing: .dark) {
            app.body
        }
        app.focus.current = .composer
        let rows = host.screen.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        #expect(!rows[0].contains("Launch site"))
        #expect(rows[23].contains("Launch site"))
        #expect(rows[23].contains("⌃K commands") && rows[23].contains("?   ⌃O"))
        #expect(!host.screen.contains("Tasks"))
        try expectSnapshot(host.svg(), named: "composer-80x24-dark")
        composer.draft.text = "One\nTwo\nThree\nFour\nFive"
        #expect(host.screen.contains("Three"))
        #expect(!host.screen.contains("Four"))
    }

    /// `r` on an agent's message while browsing starts a reply to them, and gives the composer the keyboard.
    @Test func replyStartsTheDraftWithTheirMention() async throws {
        let app = try await Studio.app()
        let composer = try #require(app.composer)
        let host = TestHost(size: Size(columns: 140, rows: 40), playing: .dark) {
            app.body
        }
        composer.draft.text = ""
        host.press(.escape)
        host.press(.escape)
        host.press(Key("k"))
        host.press(Key("r"))
        #expect(app.focus.current == .composer)
        #expect(composer.draft.text == "@ada ")
        #expect(host.screen.contains("To Ada"))
    }

    /// The tray never shows a stub. As the edge narrows it gives up the tasks' diff, the preview, the end of the
    /// artifact's title down to 16 columns, the artifact, and the tasks last.
    /// A click in the field gives the composer the keyboard from the docked list and overview, from browsing, which
    /// lets go of the message, and through either drawer's dim, which closes. A click on the border puts the cursor at
    /// the draft's end.
    @Test func aClickInTheComposerTakesTheKeyboardFromAnywhere() async throws {
        let app = try await Studio.busyApp()
        let transcript = try #require(app.transcript), composer = try #require(app.composer)
        let host = TestHost(size: Size(columns: 200, rows: 40), reduceMotion: true) { app.body }
        func point(of words: String) throws -> Point { try #require(host.points(of: words).last) }
        app.focus.current = .channelList
        host.click(at: try point(of: "@mention an agent"))
        #expect(app.focus.current == .composer)
        app.focus.current = .channelList
        host.moveToTheOverview()
        #expect(app.focus.current == .overview)
        host.click(at: try point(of: "@mention an agent"))
        #expect(app.focus.current == .composer)
        host.press(.escape)
        #expect(transcript.selected != nil)
        host.click(at: try point(of: "@mention an agent"))
        #expect(app.focus.current == .composer)
        #expect(transcript.selected == nil)

        // Each drawer covers one end of the field, so the click lands on the other.
        host.resize(to: Size(columns: 96, rows: 40))
        let field = try point(of: "@mention an agent").row
        for (key, column) in [(Key("b", .control), 70), (Key("o", .control), 6)] {
            host.press(key)
            #expect(app.drawer != nil)
            host.click(at: Point(column: column, row: field))
            #expect(app.drawer == nil)
            #expect(app.focus.current == .composer)
        }

        composer.draft.text = "Ship B"
        composer.cursor = 0
        app.focus.current = .channelList
        host.click(at: try point(of: "╰"))
        #expect(app.focus.current == .composer)
        #expect(composer.cursor == 6)
    }

    @Test func theTrayGivesThingsUpInOrder() {
        let tray = Composer.Tray(artifact: ("Waitlist signup review notes", 1), preview: "localhost:5173",
                                 tasks: "Tasks 1/5", diff: 8)
        func shows(_ columns: Int) -> String {
            let fit = tray.fitted(within: columns)
            return [fit.artifact.map { "title \($0)" }, fit.preview ? "preview" : nil, fit.tasks ? "tasks" : nil,
                    fit.diff ? "diff" : nil].compactMap(\.self).joined(separator: ", ")
        }
        #expect(shows(75) == "title 28, preview, tasks, diff")
        #expect(shows(74) == "title 28, preview, tasks")
        #expect(shows(65) == "title 28, tasks")
        #expect(shows(48) == "title 27, tasks")
        #expect(shows(37) == "title 16, tasks")
        #expect(shows(36) == "tasks")
        #expect(shows(13) == "")
    }
}
