import Foundation
import Observation
import Starling
import StarlingTesting
import Testing
import ToyBoxKit
@testable import Toy

@Suite(.timeLimit(.minutes(1)))
struct TranscriptTests {
    /// Every row kind the Gallery holds, at 140 columns and compact at 58, for the design's sign-off, with older
    /// history that couldn't load above them, and a message that didn't send and one sending below.
    @Test(arguments: [Size(columns: 140, rows: 60), Size(columns: 58, rows: 70)])
    func theGallerysRows(size: Size) async throws {
        let app = try await Studio.app()
        app.open(try #require(app.servers.catalogs.first?.target("gallery")))
        let transcript = try #require(app.transcript)
        for await knows in Observations({ transcript.knowsLanding }) where knows { break }
        // The composer has the keyboard, as it does once toy lands.
        app.focus.current = .composer
        // A second after the outbox's clock, so the message still sending says so.
        let host = TestHost(size: size, playing: .dark, wallClock: Studio.now.addingTimeInterval(1)) { app.body }
        let store = transcript.store
        for await failed in Observations({ store.historyError != nil }) where failed { break }
        await app.outbox.send("Can we ship it tonight?", to: "gallery", on: store.api.baseURL)
        await app.outbox.send("Ping me when it's live.", to: "gallery", on: store.api.baseURL)
        for await states in Observations({ store.sending.map(\.state) }) where states == [.notSent, .sending] { break }
        try expectSnapshot(host.svg(), named: "transcript-gallery-\(size.columns)")
    }

    /// A message still sending says so once it's taken a second, even with motion held still.
    @Test func sendingShowsAfterASecondUnderReducedMotion() async throws {
        let app = try await Studio.app()
        let store = try #require(app.transcript?.store)
        let host = TestHost(size: Size(columns: 140, rows: 40), reduceMotion: true,
                            wallClock: Studio.now) { app.body }
        await app.outbox.send("Can we ship it tonight?", to: store.id, on: store.api.baseURL)
        await app.outbox.send("Ping me when it's live.", to: store.id, on: store.api.baseURL)
        for await states in Observations({ store.sending.map(\.state) }) where states == [.notSent, .sending] { break }
        host.update()
        #expect(host.screen.contains("Ping me when it's live."))
        #expect(!host.screen.contains("Sending "))
        host.advance(by: .seconds(2))
        #expect(host.screen.contains("Sending "))
    }

    /// Presence says once who's working. Two agents' statuses stay out of it, and one agent's follows only when it
    /// wrote one, never a bare "Working".
    @Test func presenceSaysWhosWorkingOnce() async throws {
        let busy = try await Studio.busyApp()
        let two = TestHost(size: Size(columns: 140, rows: 40), reduceMotion: true) { busy.body }
        let both = try #require(two.screen.split(separator: "\n").first { $0.contains("are working") })
        #expect(both.contains("Ada and Iris are working"))
        #expect(!both.contains("·"))

        var state = Studio.launchSite
        state.members = state.members.map { member in
            var member = member
            member.status = member.id == "ada" ? ChannelAgent.Status(state: "working") : nil
            return member
        }
        var catalog = Studio.studio
        catalog.working = ["ada"]
        let app = try ToyApp.scratch(FakeServer.host(FakeServer.server(named: "mac-studio"), catalog: catalog,
                                                     channels: [state]), now: Studio.now)
        let servers = app.servers
        for await isLive in Observations({ servers.shown.first?.connection == .connected }) where isLive { break }
        app.open(try #require(app.servers.catalogs.first?.target("launch-site")))
        let store = try #require(app.transcript?.store)
        for await count in Observations({ store.presence.count }) where count > 0 { break }
        let one = TestHost(size: Size(columns: 140, rows: 40), reduceMotion: true) { app.body }
        let ada = try #require(one.screen.split(separator: "\n").first { $0.contains("is working") })
        #expect(ada.contains("Ada is working"))
        #expect(!ada.contains("·"))
    }

    /// A click on how many more lines a folded message has shows it whole.
    @Test func aClickUnfoldsAMessage() async throws {
        let app = try await Studio.app()
        let host = TestHost(size: Size(columns: 58, rows: 40), reduceMotion: true) { app.body }
        host.click(at: try #require(host.point(of: "more lines")))
        #expect(!host.screen.contains("more lines"))
        #expect(host.screen.contains("preview prop under 90 characters"))
    }

    /// A click on a shared artifact's title opens it in the reader, as each title on the Mac is a link.
    @Test func aClickOnASharedArtifactOpensItInTheReader() async throws {
        let app = try await Studio.busyApp()
        let host = TestHost(size: Size(columns: 140, rows: 40), reduceMotion: true) { app.body }
        for _ in 0..<10 where !host.screen.contains("Pixel shared Hero directions") { host.press(Key(.pageUp)) }
        let title = try #require(host.point(of: "Pixel shared Hero directions"))
        host.click(at: Point(column: title.column + ColumnWidth.of("Pixel shared Hero "), row: title.row))
        #expect(app.reader.session.artifact?.id == "hero")
        #expect(app.focus.current == .reader)
    }

    /// A click on a code block's Copy Code copies the code as it was written, and its header says `✓ Copied` for
    /// 1.5 s. Browsing, `y` copies every block in the message the same way.
    @Test(arguments: [false, true])
    func copyCodeCopiesTheCodeAsItWasWritten(byKey: Bool) async throws {
        let app = try await Studio.app()
        let transcript = try #require(app.transcript)
        let host = TestHost(size: Size(columns: 140, rows: 40), reduceMotion: true, wallClock: Studio.now) { app.body }
        if byKey {
            app.focus.current = .composer
            host.press(.escape)
            for _ in 0..<10 where transcript.selected != "message-6" { host.press(Key("k")) }
            host.press(Key("y"))
        } else {
            for _ in 0..<10 where !host.screen.contains("❐ Copy Code") { host.press(Key(.pageUp)) }
            host.click(at: try #require(host.point(of: "Copy Code")))
        }
        #expect(host.copied == ["await fetch(\"/api/waitlist\", { method: \"POST\", body })"])
        #expect(host.screen.contains("✓ Copied"))
        host.advance(by: .seconds(1.5))
        #expect(!host.screen.contains("✓ Copied"))
    }

    /// ↑ from an empty composer browses the newest message, and ↓ past the newest goes back to writing. With a draft,
    /// ↑ stays in it.
    @Test func upAndDownMoveBetweenTheComposerAndTheMessages() async throws {
        let app = try await Studio.app()
        let transcript = try #require(app.transcript)
        let host = TestHost(size: Size(columns: 140, rows: 40), reduceMotion: true) { app.body }
        app.focus.current = .composer
        host.press(Key(.up))
        #expect(app.focus.current == .transcript)
        let newest = try #require(transcript.selected)
        host.press(Key(.up))
        #expect(transcript.selected != newest)
        host.press(Key(.down))
        #expect(transcript.selected == newest)
        host.press(Key(.down))
        #expect(app.focus.current == .composer)
        #expect(transcript.selected == nil)
        host.type("hi")
        host.press(Key(.up))
        #expect(app.focus.current == .composer)
    }

    /// A click on a reaction chip names who reacted under it, in ToyBoxKit's words, without taking the keyboard, and
    /// the bar says Esc closes it. A second click on the chip closes it, and so do Esc and a click elsewhere, which
    /// then do nothing more, except that a click on another chip opens that one's.
    @Test func aReactionChipNamesWhoReacted() async throws {
        let app = try await Studio.busyApp()
        let host = TestHost(size: Size(columns: 140, rows: 44), reduceMotion: true) { app.body }
        app.focus.current = .composer
        func chip() throws -> Point { try #require(host.point(of: "👍")) }
        host.click(at: try chip())
        #expect(host.screen.contains("👍 Agreed"))
        #expect(app.focus.current == .composer)
        #expect(host.statusBar.contains("⎋ close"))
        host.click(at: try chip())
        #expect(!host.screen.contains("👍 Agreed"))

        host.click(at: try chip())
        host.press(.escape)
        #expect(!host.screen.contains("👍 Agreed"))
        #expect(app.focus.current == .composer)

        // A click elsewhere closes it and does nothing more, and one on another chip opens that one's.
        host.click(at: try chip())
        let bugBash = try #require(host.point(of: "Bug bash"))
        host.click(at: Point(column: 10, row: bugBash.row))
        #expect(!host.screen.contains("👍 Agreed"))
        #expect(app.openChannel?.channelID == "launch-site")
        host.click(at: try chip())
        host.click(at: try #require(host.point(of: "❤️")))
        #expect(!host.screen.contains("👍 Agreed"))
        #expect(host.screen.contains("Loved this"))
    }

    /// A post you start takes the transcript to the latest, wherever you'd scrolled back to.
    @Test func sendingGoesToTheLatest() async throws {
        let app = try await Studio.app()
        let store = try #require(app.transcript?.store)
        let host = TestHost(size: Size(columns: 140, rows: 40), reduceMotion: true) { app.body }
        host.press(Key(.pageUp))
        host.press(Key(.pageUp))
        #expect(host.screen.contains("↓ Latest ⌃J"))
        app.focus.current = .composer
        host.type("Ship B tonight.")
        let transcript = try #require(app.transcript)
        let before = transcript.version
        host.press(Key(.enter))
        for await sent in Observations({ store.sending.map(\.text) }) where sent.contains("Ship B tonight.") { break }
        // The transcript follows the store on its own, so wait for it to see the post.
        for await version in Observations({ transcript.version }) where version > before { break }
        host.update()
        host.update()
        #expect(!host.screen.contains("↓ Latest ⌃J"))
        #expect(host.screen.contains("Ship B tonight."))
    }

    @Test func pageUpLeavesTheLatestMessageAndControlJComesBack() async throws {
        let app = try await Studio.app()
        let transcript = try #require(app.transcript)
        let host = TestHost(size: Size(columns: 140, rows: 40), playing: .dark) {
            app.body
        }
        #expect(host.screen.contains("Press 1–3, or type a reply"))
        host.press(Key(.pageUp))
        #expect(!host.screen.contains("Press 1–3, or type a reply"))
        // The pill sits at the presence row's far end, so it covers no message.
        let pill = try #require(host.screen.split(separator: "\n").first { $0.contains("↓ Latest ⌃J") })
        #expect(pill.contains("working"))
        let top = transcript.place.contentOffset.y
        host.scroll(.down, at: Point(column: 50, row: 30))
        #expect(transcript.place.contentOffset.y > top)
        host.press(Key("j", .control))
        #expect(host.screen.contains("Press 1–3, or type a reply"))
        #expect(!host.screen.contains("Latest ⌃J"))
    }

    /// Another channel opened at the same size draws as it does when it's the first one open, scrolled back too, since
    /// its transcript starts fresh rather than keeping the last one's size and each row's height.
    @Test func anotherChannelDrawsAsIfItWereTheFirst() async throws {
        func gallery(afterDrawingAnother: Bool) async throws -> String {
            // Launch site is open, and drawn first when it's the other one.
            let app = try await Studio.app()
            let size = Size(columns: 140, rows: 40)
            let first = afterDrawingAnother ? TestHost(size: size, reduceMotion: true) { app.body } : nil
            first?.update()
            app.open(try #require(app.servers.catalogs.first?.target("gallery")))
            let transcript = try #require(app.transcript)
            for await knows in Observations({ transcript.knowsLanding }) where knows { break }
            let host = first ?? TestHost(size: size, reduceMotion: true) { app.body }
            host.update()
            host.press(Key(.pageUp))
            host.press(Key(.pageUp))
            return host.screen
        }
        let fresh = try await gallery(afterDrawingAnother: false)
        #expect(fresh.contains("Here are both signup states"))
        #expect(try await gallery(afterDrawingAnother: true) == fresh)
    }

    /// A channel you leave lets go of its transcript, with its rows and pictures, rather than following its store on,
    /// and of its composer.
    @Test func aChannelLeftBehindLetsGoOfItsTranscript() async throws {
        let app = try await Studio.app()
        let host = TestHost(size: Size(columns: 140, rows: 40), reduceMotion: true) { app.body }
        weak let left = app.transcript
        weak let composer = app.composer
        app.open(try #require(app.servers.catalogs.first?.target("gallery")))
        host.update()
        #expect(left == nil)
        #expect(composer == nil)
    }

    /// A channel with unread messages is read through its newest as it lands, as the other clients read it, though
    /// nothing arrives after and you leave it at once, so it doesn't stay unread.
    @Test func openingAChannelReadsItAsItLands() async throws {
        let app = try await Studio.app()
        let store = try #require(app.transcript?.store)
        let latest = try #require(store.state?.channel.latestSequence)
        #expect(latest > Studio.launchSite.channel.seenThrough)
        let host = TestHost(size: Size(columns: 140, rows: 40), reduceMotion: true) { app.body }
        #expect(host.screen.contains("New"))
        app.open(try #require(app.servers.catalogs.first?.target("gallery")))
        host.update()
        #expect(await FakeServer.read(through: latest, in: "launch-site", on: store.api.baseURL.absoluteString))
    }

    /// What arrives while the terminal is in the background stays unread, as the Mac reads only its key window, and
    /// coming back moves New to the first of it and reads it.
    @Test func whatArrivesWhileTheTerminalIsAwayWaitsForYourReturn() async throws {
        let app = try await Studio.app()
        let store = try #require(app.transcript?.store)
        let address = store.api.baseURL.absoluteString
        let host = TestHost(size: Size(columns: 140, rows: 40), reduceMotion: true) { app.body }
        let latest = try #require(store.state?.channel.latestSequence)
        #expect(await FakeServer.read(through: latest, in: "launch-site", on: address))
        host.setFocused(false)
        FakeServer.send(ChannelMessage(id: "message-10", sequence: 10, timestamp: "2026-12-08T19:40:00Z",
                                       sender: .agent("ada"), content: .text("Ada has the waitlist live.")),
                        revision: 10, in: "launch-site", on: address)
        for await count in Observations({ store.messages.count }) where count == 10 { break }
        host.update()
        func row(_ text: String) throws -> Int {
            try #require(host.screen.split(separator: "\n", omittingEmptySubsequences: false).firstIndex {
                text == "New" ? $0.hasSuffix("─ New") : $0.contains(text)
            })
        }
        #expect(try row("New") < row("Which hero should we ship"))

        host.setFocused(true)
        #expect(try row("Which hero should we ship") < row("New"))
        #expect(try row("New") < row("Ada has the waitlist live."))
        #expect(await FakeServer.read(through: 10, in: "launch-site", on: address))
    }

    /// A transcript at the end stays there as the newest message's pictures arrive and grow it, though the store
    /// changes in the same frame, as the server's echo of the landing's read does.
    @Test func picturesArrivingWithAStoreChangeKeepTheEndInView() async throws {
        let app = try await Studio.app()
        let transcript = try #require(app.transcript)
        let store = transcript.store
        let address = store.api.baseURL.absoluteString
        let host = TestHost(size: Size(columns: 140, rows: 40), playing: .dark) { app.body }
        FakeServer.serve(["/pictures/a.png": try #require(Data(base64Encoded: Studio.picture(of: [.a]))),
                          "/pictures/b.png": try #require(Data(base64Encoded: Studio.picture(of: [.b])))], on: address)
        FakeServer.send(ChannelMessage(id: "message-10", sequence: 10, timestamp: "2026-12-08T19:40:00Z",
                                       sender: .agent("pixel"), content: .text("Both layouts, side by side."),
                                       attachments: [ChannelAttachment(name: "a.png", url: "/pictures/a.png", mimeType: "image/png"),
                                                     ChannelAttachment(name: "b.png", url: "/pictures/b.png", mimeType: "image/png")]),
                        revision: 10, in: "launch-site", on: address)
        for await count in Observations({ store.messages.count }) where count == 10 { break }
        #expect(host.screen.contains("a.png"))
        // Both pictures arrive, then the store changes, before the next frame.
        let pictures = transcript.pictures
        for await arrivals in Observations({ pictures.arrivals }) where arrivals == 2 { break }
        let version = transcript.version
        FakeServer.read(10, revision: 11, in: "launch-site", on: address)
        for await now in Observations({ transcript.version }) where now != version { break }
        let rows = host.screen.split(separator: "\n", omittingEmptySubsequences: false)
        let words = try #require(rows.firstIndex { $0.contains("Both layouts, side by side.") })
        let presence = try #require(rows.firstIndex { $0.contains("are working") })
        #expect(rows[words..<presence].filter { $0.contains("▀▀▀") }.count == 6)
    }

    /// A picture whose size the server states holds the cells it will take while it loads, so the transcript doesn't
    /// move when it arrives.
    @Test func aSizedPictureHoldsItsPlaceWhileItLoads() async throws {
        let app = try await Studio.app()
        let transcript = try #require(app.transcript)
        let store = transcript.store
        let address = store.api.baseURL.absoluteString
        let host = TestHost(size: Size(columns: 140, rows: 40), playing: .dark) { app.body }
        FakeServer.serve(["/pictures/a.png": try #require(Data(base64Encoded: Studio.picture(of: [.a])))], on: address)
        FakeServer.send(ChannelMessage(id: "message-10", sequence: 10, timestamp: "2026-12-08T19:40:00Z",
                                       sender: .agent("pixel"), content: .text("The headline layout."),
                                       attachments: [ChannelAttachment(name: "a.png", url: "/pictures/a.png",
                                                                       mimeType: "image/png", width: 180, height: 160)]),
                        revision: 10, in: "launch-site", on: address)
        for await count in Observations({ store.messages.count }) where count == 10 { break }
        func rows() -> [Substring] { host.screen.split(separator: "\n", omittingEmptySubsequences: false) }
        let loading = rows()
        let words = try #require(loading.firstIndex { $0.contains("The headline layout.") })
        let pictures = transcript.pictures
        for await arrivals in Observations({ pictures.arrivals }) where arrivals == 1 { break }
        let arrived = rows()
        #expect(arrived.firstIndex { $0.contains("The headline layout.") } == words)
        #expect(arrived[(words + 1)...].prefix { $0.contains("▀") }.count == 8)
        #expect(arrived.firstIndex { $0.contains("are working") } == loading.firstIndex { $0.contains("are working") })
    }

    /// A sized picture that's slow to load shows only its cells on the raise at first, then a spinner and its name on
    /// their middle row, a column in from each side and cut in the middle to fit.
    @Test func aSlowSizedPictureSaysWhatItIs() async throws {
        let app = try await Studio.app()
        let transcript = try #require(app.transcript)
        let store = transcript.store
        let address = store.api.baseURL.absoluteString
        let host = TestHost(size: Size(columns: 96, rows: 40), playing: .light) { app.body }
        FakeServer.send(ChannelMessage(id: "message-10", sequence: 10, timestamp: "2026-12-08T19:40:00Z",
                                       sender: .agent("pixel"), content: .text("The headline layout."),
                                       attachments: [ChannelAttachment(name: "hero-headline.png", url: "/pictures/slow.png",
                                                                       mimeType: "image/png", width: 180, height: 160)]),
                        revision: 10, in: "launch-site", on: address)
        for await count in Observations({ store.messages.count }) where count == 10 { break }
        #expect(!host.screen.contains("hero-headline.png"))
        await host.wait(for: MessageParts.Attachments.patience)
        let rows = host.screen.split(separator: "\n", omittingEmptySubsequences: false)
        let words = try #require(rows.firstIndex { $0.contains("The headline layout.") })
        #expect(rows.firstIndex { $0.contains(" ⋯ hero-hea…ine.png") } == words + 4)
        try expectSnapshot(host.svg(), named: "transcript-picture-loading-96-light")
    }

    /// Scrolled away from the newest message, the pill counts what arrives below.
    @Test func whatArrivesBelowIsCountedWhileYoureAway() async throws {
        let app = try await Studio.app()
        let transcript = try #require(app.transcript)
        let host = TestHost(size: Size(columns: 140, rows: 30), playing: .dark) {
            app.body
        }
        host.press(Key(.pageUp))
        let address = transcript.store.api.baseURL.absoluteString
        for (index, text) in ["Ada has the waitlist live.", "Iris checked it on a phone.", "Kit tightened the copy."].enumerated() {
            let sequence = 10 + index
            FakeServer.send(ChannelMessage(id: "message-\(sequence)", sequence: sequence, timestamp: "2026-12-08T19:4\(index):00Z",
                                           sender: .agent("ada"), content: .text(text)),
                            revision: sequence, in: "launch-site", on: address)
        }
        let store = transcript.store
        for await count in Observations({ store.messages.count }) where count == 12 { break }
        #expect(host.screen.contains("↓ 3 new"))
        try expectSnapshot(host.svg(), named: "transcript-arrived-140")
        // A click on the pill goes to the newest message.
        host.click(at: try #require(host.point(of: "3 new")))
        #expect(host.screen.contains("Kit tightened the copy."))
        #expect(!host.screen.contains("3 new"))
    }

    /// A right-click on a message opens its actions at the pointer, lighting it across its rows, while the composer
    /// keeps the keyboard and nothing is browsed, and an action's key does it. A right-click on a line with nothing to
    /// do opens nothing.
    @Test func aRightClickOnAMessageOffersItsActions() async throws {
        let app = try await Studio.app()
        let transcript = try #require(app.transcript)
        let host = TestHost(size: Size(columns: 96, rows: 40), playing: .light) { app.body }
        app.focus.current = .composer
        host.click(at: try #require(host.point(of: "Two hero directions")), button: .right)
        #expect(host.screen.contains("Copy Message"))
        #expect(app.focus.current == .composer)
        #expect(transcript.selected == nil)
        try expectSnapshot(host.svg(), named: "transcript-menu-96-light")
        host.press(Key("c"))
        #expect(host.copied.last?.hasPrefix("@lead Two hero directions.") == true)
        #expect(!host.screen.contains("Copy Message"))
        #expect(!host.statusBar.contains("choose"))

        host.click(at: try #require(host.point(of: "New")), button: .right)
        #expect(!host.screen.contains("Copy Message"))
        #expect(!transcript.showsMenu)
    }

    /// Esc goes from the list to the composer, and from there into the transcript, on its newest message. k and j
    /// move by message, Enter opens what you can do with the one you're on, b bookmarks it, and Esc closes the actions
    /// and then goes back to writing.
    @Test func browsingMovesByMessageAndBookmarksFromTheActions() async throws {
        let app = try await Studio.app()
        let transcript = try #require(app.transcript)
        let host = TestHost(size: Size(columns: 140, rows: 40), playing: .dark) {
            app.body
        }
        host.press(Key(.escape))
        #expect(app.focus.current == .composer)
        host.press(Key(.escape))
        #expect(app.focus.current == .transcript)
        #expect(transcript.selected == "message-9")
        host.press(Key("k"))
        host.press(Key("k"))
        host.press(Key("j"))
        #expect(transcript.selected == "message-8")
        host.press(Key("c"))
        #expect(host.copied.last?.hasPrefix("@kit the confirmation email needs its subject") == true)
        host.press(Key(.enter))
        #expect(host.screen.contains("c  Copy Message"))
        #expect(host.screen.contains("b  Bookmark"))
        host.press(Key("b"))
        for await isMarked in Observations({ transcript.store.bookmarks.contains(8) }) where isMarked { break }
        #expect(!host.screen.contains("b  Bookmark"))
        host.press(Key(.enter))
        #expect(host.screen.contains("b  Remove Bookmark"))
        try expectSnapshot(host.svg(), named: "transcript-actions-140")
        host.press(Key(.escape))
        #expect(!host.screen.contains("Remove Bookmark"))
        #expect(app.focus.current == .transcript)
        host.press(Key(.escape))
        #expect(app.focus.current == .composer)
        #expect(transcript.selected == nil)
    }

    /// ⌃R from the composer, or a click on its `? Input needed`, browses on the open request, bringing it back into
    /// view from wherever you'd scrolled.
    @Test(arguments: [false, true])
    func controlROrInputNeededBrowsesOnTheRequest(byClick: Bool) async throws {
        let app = try await Studio.app()
        let transcript = try #require(app.transcript)
        let host = TestHost(size: Size(columns: 140, rows: 30), playing: .dark) { app.body }
        app.focus.current = .composer
        host.press(Key(.pageUp))
        host.press(Key(.pageUp))
        #expect(!host.screen.contains("Needs your reply"))
        if byClick {
            host.click(at: try #require(host.point(of: "Input needed")))
        } else {
            host.press(Key("r", .control))
        }
        #expect(app.focus.current == .transcript)
        for await selected in Observations({ _ = transcript.version; return transcript.selected }) where selected != nil {
            #expect(selected == "message-9")
            break
        }
        #expect(host.screen.contains("Needs your reply"))
    }

    /// ⌃F turns the presence row into Find's field, with no message selected. Typing finds the channel's matches and
    /// goes to the first, ↑ and ↓ move between them, and Esc leaves you browsing on the current one.
    @Test(arguments: [Size(columns: 140, rows: 40), Size(columns: 58, rows: 40)])
    func findGoesBetweenMatchesAndGivesTheKeyboardBack(size: Size) async throws {
        let app = try await Studio.app()
        let transcript = try #require(app.transcript)
        let host = TestHost(size: size, playing: .dark) { app.body }
        host.press(Key(.escape))
        host.press(Key("f", .control))
        #expect(app.focus.current == .find)
        #expect(transcript.selected == nil)
        host.type("hero")
        let find = transcript.find
        for await label in Observations({ find.countLabel }) where label == "1 of 3" { break }
        #expect(find.selectedSequence == 5)
        #expect(host.screen.contains("1 of 3"))
        host.press(Key(.down))
        #expect(find.selectedSequence == 7)
        let interaction = transcript.interaction
        for await progress in Observations({ interaction.revealProgress })
        where progress?.sequence == 7 && progress?.outcome == .revealed { break }
        host.advance(by: .seconds(1))
        try expectSnapshot(host.svg(), named: "transcript-find-\(size.columns)")
        host.press(Key(.up))
        #expect(find.selectedSequence == 5)
        host.press(Key(.escape))
        #expect(app.focus.current == .transcript)
        #expect(transcript.selected == "message-5")
        #expect(!host.screen.contains("1 of 3"))
    }

    /// F2 shows only your messages, the agents' to you and your bookmarks, says so in the status bar after the
    /// channel's name, and leads the keys with the way back.
    @Test func yourMessagesLeaveOutCoordinationAndSaySo() async throws {
        let app = try await Studio.app()
        let transcript = try #require(app.transcript)
        let host = TestHost(size: Size(columns: 140, rows: 50), playing: .dark) {
            app.body
        }
        #expect(host.screen.contains("Signup works end to end"))
        #expect(!host.screen.contains("F2"))
        host.press(Key(.function(2)))
        for await isYours in Observations({ transcript.filter == .yours }) where isYours { break }
        #expect(!host.screen.contains("Signup works end to end"))
        #expect(host.screen.contains("⇄ Your Messages"))
        #expect(host.screen.contains("F2 all messages"))
        try expectSnapshot(host.svg(), named: "transcript-yours-140")
        host.press(Key(.function(2)))
        for await isAll in Observations({ transcript.filter == .all }) where isAll { break }
        #expect(!host.screen.contains("Your Messages"))
    }

    /// A channel nobody's written in yet says so in the web's words, under three dots that brighten in turn.
    @Test func anEmptyChannelSaysItsLeadIsGettingStarted() async throws {
        let app = try await Studio.app()
        app.open(try #require(app.servers.catalogs.last?.target("holiday-season")))
        let transcript = try #require(app.transcript)
        for await knows in Observations({ transcript.knowsLanding }) where knows { break }
        let host = TestHost(size: Size(columns: 140, rows: 30), playing: .dark, reduceMotion: false) {
            app.body
        }
        #expect(host.screen.contains("Your lead is getting started"))
        try expectSnapshot(host.svg(), named: "transcript-empty-140")
    }

    @Test func oOpensTheMessagesPicture() async throws {
        let app = try await Studio.app()
        let transcript = try #require(app.transcript)
        let host = TestHost(size: Size(columns: 140, rows: 40), playing: .dark) {
            app.body
        }
        let opened = Opened()
        transcript.opens = { file, isPicture in opened.files.append((file.lastPathComponent, isPicture)) }
        host.press(Key(.escape))
        host.press(Key(.escape))
        host.press(Key("k"))
        host.press(Key("k"))
        #expect(transcript.selected == "message-7")
        host.press(Key("o"))
        for await count in Observations({ opened.files.count }) where count == 1 { break }
        #expect(opened.files.first?.0 == "hero-directions.png")
        #expect(opened.files.first?.1 == true)
    }

    @Observable final class Opened {
        var files: [(String, Bool)] = []
    }
}
