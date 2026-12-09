import Foundation
import Starling
import StarlingTesting
import Testing
import ToyBoxKit
@testable import Toy

/// The reader in the transcript's place: Launch copy's Markdown at a reading width, and Hero directions, an SVG, as a
/// link to the browser, opened from the overview.
@Suite(.timeLimit(.minutes(1)))
struct ReaderTests {
    @Test(arguments: [Size(columns: 140, rows: 42), Size(columns: 58, rows: 42)], [ColorScheme.light, .dark])
    func markdownReadsAtAReadingWidth(size: Size, colorScheme: ColorScheme) async throws {
        let app = try await OverviewTests.app()
        let host = TestHost(size: size, colorScheme: colorScheme,
                            capabilities: ChannelListSnapshots.capabilities(colorScheme)) { app.body }
        try await read("copy", in: app, host: host)
        #expect(host.screen.contains("Why it's different"))
        try expectSnapshot(host.svg(), named: "reader-\(size.columns)-\(colorScheme)")
    }

    @Test func anArtifactOpensFromTheOverviewAndEscPutsTheTranscriptBack() async throws {
        let app = try await OverviewTests.app()
        let host = TestHost(size: Size(columns: 140, rows: 42)) { app.body }
        try await read("copy", in: app, host: host)
        #expect(app.focus.current == .reader)
        #expect(!app.overview.isOpenAsDrawer)
        #expect(!host.screen.contains("Needs your reply"))
        host.press(Key(.escape))
        #expect(host.screen.contains("Needs your reply"))
        // The overview's drawer had the keyboard from the channel list, which gets it back.
        #expect(app.focus.current == .channelList)
    }

    /// An SVG is a link to the browser, which `o` opens too, and the status bar says so.
    @Test func anSVGOpensInTheBrowserThroughALinkOrO() async throws {
        let app = try await OverviewTests.app()
        let host = TestHost(size: Size(columns: 96, rows: 30)) { app.body }
        var opened: [URL] = []
        app.reader.opens = { opened.append($0) }
        try await read("hero", in: app, host: host)
        let address = try #require(app.transcript?.store.api.resourceURL("/artifacts/hero.svg"))
        #expect(host.screen.contains("Open in Browser"))
        #expect(host.screen.contains(address.absoluteString))
        #expect(host.screen.contains("o open"))
        host.press(Key("o"))
        #expect(opened == [address])
    }

    /// Opens the overview's drawer and an artifact from its row with Open Artifact's key, then waits for it to load.
    private func read(_ id: String, in app: ToyApp, host: TestHost) async throws {
        host.press(Key("o", .control))
        host.advance(by: .milliseconds(200))
        app.overview.cursor = .artifact(id)
        host.press(Key("o"))
        let session = app.reader.session
        for await settled in Observations({ !session.isLoading }) where settled { break }
        host.advance(by: .milliseconds(200))
    }
}
