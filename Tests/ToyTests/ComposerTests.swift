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
        let host = TestHost(size: Size(columns: 140, rows: 40), capabilities: ChannelListSnapshots.capabilities(.dark)) {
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
        #expect(composer.field.text == "Looks great @iris ")
        #expect(host.screen.contains("To Iris"))
        let store = composer.store
        composer.field.text = "Ship it with @nobody"
        host.update()
        #expect(host.screen.contains("! No one will be notified"))
        composer.field.text = "Ship it."
        host.press(.enter)
        for await sent in Observations({ store.sending.map(\.text) }) where sent == ["Ship it."] { break }
        for await cleared in Observations({ composer.field.text.isEmpty }) where cleared { break }
    }

    /// With nothing written, a digit answers the waiting request with that quick reply.
    @Test func aDigitAnswersTheRequestFromAnEmptyComposer() async throws {
        let app = try await Studio.app()
        let composer = try #require(app.composer)
        let host = TestHost(size: Size(columns: 140, rows: 40), capabilities: ChannelListSnapshots.capabilities(.dark)) {
            app.body
        }
        host.press(.escape)
        composer.field.text = ""
        host.press(Key("2"))
        let store = composer.store
        for await sent in Observations({ store.sending.map(\.text) }) where sent == ["Ship B"] { break }
        #expect(composer.field.text.isEmpty)
    }

    /// Keys that arrive together, as a fast typist's last word and Enter do, send the whole draft, and a digit inside
    /// it is part of the sentence rather than a quick reply.
    @Test func enterRightAfterTypingSendsEveryWord() async throws {
        let app = try await Studio.app()
        let composer = try #require(app.composer)
        let host = TestHost(size: Size(columns: 140, rows: 40), capabilities: ChannelListSnapshots.capabilities(.dark)) {
            app.body
        }
        host.press(.escape)
        composer.field.text = ""
        host.type("Take 2 of the hero")
        host.press(.enter)
        let store = composer.store
        for await sent in Observations({ store.sending.map(\.text) }) where !sent.isEmpty {
            #expect(sent == ["Take 2 of the hero"])
            break
        }
    }

    /// `r` on an agent's message while browsing starts a reply to them, and gives the composer the keyboard.
    @Test func replyStartsTheDraftWithTheirMention() async throws {
        let app = try await Studio.app()
        let composer = try #require(app.composer)
        let host = TestHost(size: Size(columns: 140, rows: 40), capabilities: ChannelListSnapshots.capabilities(.dark)) {
            app.body
        }
        composer.field.text = ""
        host.press(.escape)
        host.press(.escape)
        host.press(Key("k"))
        host.press(Key("r"))
        #expect(app.focus.current == .composer)
        #expect(composer.field.text == "@ada ")
        #expect(host.screen.contains("To Ada"))
    }
}
